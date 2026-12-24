@echo off
pwsh -NoProfile -File "%~dp0..\..\..\tests\codex_test.ps1"
exit /b %errorlevel%
