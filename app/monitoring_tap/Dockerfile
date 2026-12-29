FROM python:3.12-slim-bookworm

WORKDIR /app

COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY taxicab_monitoring ./taxicab_monitoring

ENV SERVICEBUS_TOPIC_NAME=taxi-trips
ENV SERVICEBUS_SUBSCRIPTION_NAME=monitoring-tap
ENV SERVICEBUS_PREFETCH_COUNT=0
ENV SERVICEBUS_MAX_WAIT_SECONDS=30

CMD ["python", "-m", "taxicab_monitoring.consumer"]