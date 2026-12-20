# Programa la validacion cada lunes a las 7:40 con el usuario actual (debe tener la sesion iniciada).
# Para quitarla: Unregister-ScheduledTask -TaskName 'Tottus - Control de ventas'
$ErrorActionPreference = 'Stop'
$raiz = Split-Path -Parent $MyInvocation.MyCommand.Path
$script = Join-Path $raiz 'Validar-Ventas.ps1'
$accion = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -ExecutionPolicy RemoteSigned -File `"$script`"" -WorkingDirectory $raiz
$cuando = New-ScheduledTaskTrigger -Weekly -DaysOfWeek Monday -At '07:40'
$ajustes = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
Register-ScheduledTask -TaskName 'Tottus - Control de ventas' -Action $accion -Trigger $cuando -Settings $ajustes | Out-Null
Write-Host 'Listo: cada lunes a las 7:40.'
