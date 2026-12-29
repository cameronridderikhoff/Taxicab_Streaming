FROM python:3.12-slim-bookworm

WORKDIR /app

COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY taxicab_simulator ./taxicab_simulator
COPY fixtures/yellow_tripdata_sample.csv /data/yellow_tripdata_sample.csv

RUN groupadd --gid 10001 app \
    && useradd --uid 10001 --gid app --create-home --home-dir /home/app app \
    && chown -R app:app /app /data /home/app

ENV SIMULATOR_CSV_PATH=/data/yellow_tripdata_sample.csv
ENV SIMULATOR_RATE=10
ENV SIMULATOR_BATCH_SIZE=1
ENV SIMULATOR_CONCURRENCY=1
ENV SIMULATOR_LOOP=true

USER app

HEALTHCHECK --interval=30s --timeout=5s --start-period=20s --retries=3 \
  CMD python -c "import os, signal; os.kill(1, 0)"

CMD ["python", "-m", "taxicab_simulator.producer"]