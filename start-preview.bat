@echo off
chcp 65001 >nul
echo Starting DuoMatrix iPhone Duo Interactive Simulator at http://127.0.0.1:3456 ...
start "" "http://127.0.0.1:3456"
node "%~dp0preview\server.mjs"
