REM syntax: XChg_MarginReport.exe -configfile -monitoringdate [D-x/D(dd-mmm-yyyy)] -gdmInst [P/Q/T/DEV] -hznInst [P/Q/T]
XChg_MarginReport.exe "XChg_MarginReport_Config.xml" "D" "P" "P"

REM syntax: XChg_MarginReport_AggForPowerBI.exe -configfile
XChg_MarginReport_AggForPowerBI.exe "XChg_MarginReport_Config.xml"

forfiles /p Logs /m XChg_MarginReport_*.* /d -750 /c "cmd /c del @path"
exit
