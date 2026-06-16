FROM python:3.11-slim

WORKDIR /app

COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY erp_extractor.py .

CMD ["python", "erp_extractor.py"]