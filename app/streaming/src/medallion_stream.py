"""
Structured Streaming job: IoT Hub (Event Hubs-compatible endpoint) -> bronze/silver/gold Delta on ADLS Gen2.

Secrets are read from the Databricks secret scope backed by Key Vault (deployed via bundle).
Tuning knobs are CLI args for PeEx Streaming 02 experiments.
"""

from __future__ import annotations

import argparse
import sys

from pyspark.sql import DataFrame, SparkSession
from pyspark.sql.functions import avg, col, count, current_timestamp, from_json, window
from pyspark.sql.types import DoubleType, StringType, StructField, StructType


TRIP_SCHEMA = StructType(
    [
        StructField("trip_id", StringType(), True),
        StructField("pickup_datetime", StringType(), True),
        StructField("dropoff_datetime", StringType(), True),
        StructField("pickup_longitude", DoubleType(), True),
        StructField("pickup_latitude", DoubleType(), True),
        StructField("dropoff_longitude", DoubleType(), True),
        StructField("dropoff_latitude", DoubleType(), True),
        StructField("fare_amount", DoubleType(), True),
    ]
)


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Taxicab medallion structured streaming job")
    parser.add_argument("--secret-scope", default="taxicab-kv", help="Databricks secret scope name")
    parser.add_argument("--storage-account", required=True, help="ADLS Gen2 storage account name")
    parser.add_argument("--filesystem", default="processed", help="ADLS container / filesystem")
    parser.add_argument("--trigger-interval", default="10 seconds", help="Structured Streaming trigger interval")
    parser.add_argument("--max-events-per-trigger", default="10000", help="Source maxEventsPerTrigger cap")
    parser.add_argument("--watermark-delay", default="10 minutes", help="Watermark for silver aggregations")
    parser.add_argument("--shuffle-partitions", default="8", help="spark.sql.shuffle.partitions for this session")
    return parser.parse_args()


def get_dbutils(spark: SparkSession):
    from pyspark.dbutils import DBUtils  # type: ignore

    return DBUtils(spark)


def configure_adls_auth(spark: SparkSession, storage_account: str) -> None:
    spark.conf.set(f"fs.azure.account.auth.type.{storage_account}.dfs.core.windows.net", "OAuth")
    spark.conf.set(
        f"fs.azure.account.oauth.provider.type.{storage_account}.dfs.core.windows.net",
        "org.apache.hadoop.fs.azurebfs.oauth2.MsiTokenProvider",
    )


def read_telemetry_stream(spark: SparkSession, args: argparse.Namespace) -> DataFrame:
    dbutils = get_dbutils(spark)

    connection_string = dbutils.secrets.get(scope=args.secret_scope, key="iot-eventhub-connection-string")
    consumer_group = dbutils.secrets.get(scope=args.secret_scope, key="iot-eventhub-consumer-group")
    entity_path = dbutils.secrets.get(scope=args.secret_scope, key="iot-eventhub-entity-path")

    full_connection = (
        connection_string
        if "EntityPath=" in connection_string
        else f"{connection_string};EntityPath={entity_path}"
    )

    return (
        spark.readStream.format("eventhubs")
        .option("eventhubs.connectionString", full_connection)
        .option("eventhubs.consumerGroup", consumer_group)
        .option(
            "eventhubs.startingPosition",
            '{"offset": "-1", "seqNo": -1, "enqueuedTime": null, "isInclusive": true}',
        )
        .option("maxEventsPerTrigger", args.max_events_per_trigger)
        .load()
    )


def parse_envelope(raw_df: DataFrame) -> DataFrame:
    body_json = raw_df.select(col("body").cast("string").alias("body_str"), col("enqueuedTime"))
    return body_json.select(
        from_json(col("body_str"), TRIP_SCHEMA).alias("trip"),
        col("enqueuedTime"),
        current_timestamp().alias("ingest_ts"),
    ).select("trip.*", "enqueuedTime", "ingest_ts")


def main() -> None:
    args = parse_args()
    spark = SparkSession.builder.appName("taxicab-medallion-stream").getOrCreate()
    spark.conf.set("spark.sql.shuffle.partitions", args.shuffle_partitions)
    configure_adls_auth(spark, args.storage_account)

    base = f"abfss://{args.filesystem}@{args.storage_account}.dfs.core.windows.net"
    bronze_path = f"{base}/bronze/trips"
    silver_path = f"{base}/silver/trips_by_minute"
    gold_path = f"{base}/gold/trip_fare_summary"

    raw = read_telemetry_stream(spark, args)
    bronze_df = parse_envelope(raw)

    bronze_df.writeStream.format("delta").outputMode("append").option(
        "checkpointLocation", f"{base}/_checkpoints/bronze"
    ).option("path", bronze_path).trigger(processingTime=args.trigger_interval).start()

    silver_input = (
        spark.readStream.format("delta")
        .load(bronze_path)
        .withWatermark("ingest_ts", args.watermark_delay)
    )

    silver_df = (
        silver_input.groupBy(window(col("ingest_ts"), "1 minute"), col("pickup_datetime"))
        .agg(count("*").alias("trip_count"))
        .select(
            col("pickup_datetime"),
            col("trip_count"),
            col("window.start").alias("window_start"),
            col("window.end").alias("window_end"),
        )
    )

    silver_df.writeStream.format("delta").outputMode("append").option(
        "checkpointLocation", f"{base}/_checkpoints/silver"
    ).option("path", silver_path).trigger(processingTime=args.trigger_interval).start()

    gold_input = spark.readStream.format("delta").load(bronze_path)

    gold_df = gold_input.groupBy("pickup_datetime").agg(
        avg("fare_amount").alias("avg_fare"),
        count("trip_id").alias("trip_count"),
    )

    gold_df.writeStream.format("delta").outputMode("complete").option(
        "checkpointLocation", f"{base}/_checkpoints/gold"
    ).option("path", gold_path).trigger(processingTime=args.trigger_interval).start()

    spark.streams.awaitAnyTermination()


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:  # noqa: BLE001 — surface failure to the job run
        print(f"medallion_stream failed: {exc}", file=sys.stderr)
        raise