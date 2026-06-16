FROM python:3.11-slim

WORKDIR /app

COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY lake_to_warehouse.py .

CMD ["python", "lake_to_warehouse.py"]