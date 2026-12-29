FROM python:3.12-slim-bookworm

WORKDIR /app

COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY taxicab_simulator ./taxicab_simulator
COPY fixtures/yellow_tripdata_sample.csv /data/yellow_tripdata_sample.csv

ENV SIMULATOR_CSV_PATH=/data/yellow_tripdata_sample.csv
ENV SIMULATOR_RATE=10
ENV SIMULATOR_BATCH_SIZE=1
ENV SIMULATOR_CONCURRENCY=1
ENV SIMULATOR_LOOP=true

CMD ["python", "-m", "taxicab_simulator.producer"]