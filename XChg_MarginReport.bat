@echo off
SETLOCAL EnableDelayedExpansion

set batfile="XChg_MarginReport.bat"
set logfile=\\main\apl\AppleBox\RiskIT\DB_Reporting\rma\logs_srv04976\XChg_MarginReport.txt
set flag_result="SUCCESS"
set technical_info=""

echo ================================================================ >> %logfile%
echo %batfile% starting: %date% %time% >> %logfile%
echo ------------------------------------------------------ >> %logfile%

REM syntax: XChg_MarginReport.exe -configfile -monitoringdate [D-x/D(dd-mmm-yyyy)] -gdmInst [P/Q/T/DEV] -hznInst [P/Q/T]
XChg_MarginReport.exe "XChg_MarginReport_Config.xml" "D" "P" "P" >> %logfile% 2>&1 || set flag_result="FAILURE"

REM syntax: XChg_MarginReport_AggForPowerBI.exe -configfile
XChg_MarginReport_AggForPowerBI.exe "XChg_MarginReport_Config.xml" >> %logfile% 2>&1 || set flag_result="FAILURE"

forfiles /p Logs /m XChg_MarginReport_*.* /d -750 /c "cmd /c del @path"

echo ------------------------------------------------------ >> %logfile%
echo Technical info: %technical_info% >> %logfile%
echo ------------------------------------------------------ >> %logfile%
echo Result info: %flag_result% >> %logfile%
echo ------------------------------------------------------ >> %logfile%
echo %batfile% finished: %date% %time% >> %logfile%
echo ================================================================ >> %logfile%

exit

