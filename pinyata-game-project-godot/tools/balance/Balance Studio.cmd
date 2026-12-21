@echo off
setlocal
pushd "%~dp0..\.." || exit /b 1
set "BALANCE_TEST="
if /i "%~1"=="--smoke" set "BALANCE_TEST=1"
powershell.exe -NoLogo -NoProfile -Command ^
 "$ErrorActionPreference = 'Stop';" ^
 "$metadata = '.godot/editor/project_metadata.cfg';" ^
 "$engine = $env:GODOT4;" ^
 "if (!$engine -and (Test-Path -LiteralPath $metadata)) { $line = Select-String -LiteralPath $metadata -Pattern '^executable_path=' | Select-Object -First 1; if ($line) { $engine = $line.Line.Split([char]34)[1] } };" ^
 "if (!$engine -or !(Test-Path -LiteralPath $engine -PathType Leaf)) { $engine = (Get-Command godot4.exe,godot.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1).Source };" ^
 "if (!$engine) { throw 'Open this project in Godot 4.8 first, or set GODOT4 to the executable path.' };" ^
 "$launch = @('--path','.','--maximized','res://tools/balance/BalanceStudio.tscn');" ^
 "if ($env:BALANCE_TEST) { $launch += @('--quit-after','30','--audio-driver','Dummy'); $process = Start-Process -FilePath $engine -ArgumentList $launch -PassThru -Wait; exit $process.ExitCode };" ^
 "Start-Process -FilePath $engine -ArgumentList $launch"
set "RESULT=%ERRORLEVEL%"
popd
if not "%RESULT%"=="0" if not defined BALANCE_TEST pause
exit /b %RESULT%
