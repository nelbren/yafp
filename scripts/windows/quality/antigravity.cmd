@echo off
pwsh -NoProfile -File "%~dp0..\..\..\tests\antigravity_test.ps1"
exit /b %errorlevel%
