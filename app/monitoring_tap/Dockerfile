FROM python:3.12-slim-bookworm

WORKDIR /app

COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY taxicab_monitoring ./taxicab_monitoring

RUN groupadd --gid 10001 app \
    && useradd --uid 10001 --gid app --create-home --home/app app \
    && chown -R app:app /app /home/app

ENV SERVICEBUS_TOPIC_NAME=taxi-trips
ENV SERVICEBUS_SUBSCRIPTION_NAME=monitoring-tap
ENV SERVICEBUS_PREFETCH_COUNT=0
ENV SERVICEBUS_MAX_WAIT_SECONDS=30

USER app

HEALTHCHECK --interval=30s --timeout=5s --start-period=20s --retries=3 \
  CMD python -c "import os, signal; os.kill(1, 0)"

CMD ["python", "-m", "taxicab_monitoring.consumer"]