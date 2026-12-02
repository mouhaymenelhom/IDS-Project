@echo off
cd /d "%~dp0.."
docker compose up -d elasticsearch || (echo Docker Desktop must be running & exit /b 1)
echo Waiting for Elasticsearch...
for /l %%i in (1,1,60) do (
  curl -s http://localhost:9200 >nul 2>&1 && goto ready
  timeout /t 2 >nul
)
echo Elasticsearch did not become ready in time. Check: docker logs nids-es
exit /b 1
:ready
echo Elasticsearch is up at http://localhost:9200
