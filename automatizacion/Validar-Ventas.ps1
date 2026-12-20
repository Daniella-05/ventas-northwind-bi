# Carga (opcional) y validacion del Data Mart de ventas. Solo lee las bases de datos;
# lo unico que puede modificarlas es el paquete SSIS, si se indica en config.json.
# Codigo de salida: 0 = todo cuadra, 1 = hay diferencias, 2 = error de ejecucion.
$ErrorActionPreference = 'Stop'
$raiz = Split-Path -Parent $MyInvocation.MyCommand.Path
$salida = Join-Path $raiz 'reportes'
New-Item -ItemType Directory -Force -Path $salida | Out-Null
$log = Join-Path $salida 'historial.log'
$cultura = [Globalization.CultureInfo]::GetCultureInfo('es-PE')

function Escribir-Log([string]$texto) {
    $linea = (Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + '  ' + $texto
    Add-Content -Path $log -Value $linea -Encoding UTF8
    Write-Host $linea
}

function Consultar([string]$base, [string]$sql) {
    $b = New-Object System.Data.SqlClient.SqlConnectionStringBuilder
    $b['Data Source'] = $cfg.Servidor
    $b['Initial Catalog'] = $base
    $b['Integrated Security'] = $true
    $cn = New-Object System.Data.SqlClient.SqlConnection $b.ConnectionString
    try {
        $da = New-Object System.Data.SqlClient.SqlDataAdapter $sql, $cn
        $dt = New-Object System.Data.DataTable
        [void]$da.Fill($dt)
        return ,@($dt.Rows)
    } finally { $cn.Dispose() }
}

function Html([string]$t) { return [Net.WebUtility]::HtmlEncode($t) }

try {
    $cfg = Get-Content (Join-Path $raiz 'config.json') -Raw -Encoding UTF8 | ConvertFrom-Json

    # 1. ETL con SSIS (solo si se indico un paquete)
    if ($cfg.PaqueteSsis) {
        if (-not (Test-Path $cfg.PaqueteSsis)) { throw "No existe el paquete SSIS: $($cfg.PaqueteSsis)" }
        Escribir-Log 'Ejecutando paquete SSIS'
        & dtexec.exe /File $cfg.PaqueteSsis | Out-File (Join-Path $salida 'ssis_ultimo.txt') -Encoding UTF8
        if ($LASTEXITCODE -ne 0) { throw "SSIS termino con codigo $LASTEXITCODE. Revise reportes\ssis_ultimo.txt" }
    }

    # 2. Ubicar FactVentas, la columna del pedido y su relacion con DimFecha
    $t = Consultar $cfg.BaseDatos "SELECT QUOTENAME(SCHEMA_NAME(schema_id)) + '.' + QUOTENAME(name) AS Tabla FROM sys.tables WHERE name = 'FactVentas'"
    if ($t.Count -ne 1) { throw "Se esperaba una tabla FactVentas y se encontraron $($t.Count)" }
    $fact = $t[0].Tabla
    $c = Consultar $cfg.BaseDatos "SELECT name FROM sys.columns WHERE object_id = OBJECT_ID('$fact') AND name IN ('OrderID','IdPedido')"
    if ($c.Count -lt 1) { throw 'FactVentas no tiene la columna OrderID ni IdPedido' }
    $pedido = '[' + $c[0].name + ']'
    $importe = 'SUM(CAST(PrecioUnitario AS float) * Cantidad * (1 - CAST(Descuento AS float)))'

    # 3. Totales del Data Mart
    $m = (Consultar $cfg.BaseDatos "SELECT COUNT(*) AS Lineas, COUNT(DISTINCT $pedido) AS Pedidos, SUM(CAST(Cantidad AS bigint)) AS Unidades, $importe AS Venta FROM $fact")[0]
    if ([int]$m.Lineas -eq 0) { throw 'FactVentas esta vacia' }

    # 4. Totales esperados: la base de origen; si no tiene las tablas, los del informe
    $fuente = 'totales del informe 3.2'
    $e = [pscustomobject]@{ Lineas = 2155; Pedidos = 830; Unidades = 51317; Venta = 1265793.0395 }
    if ($cfg.BaseOrigen) {
        $hay = (Consultar $cfg.BaseOrigen "SELECT CASE WHEN OBJECT_ID('dbo.[Order Details]') IS NULL THEN 0 ELSE 1 END AS Hay")[0].Hay
        if ($hay -eq 1) {
            $e = (Consultar $cfg.BaseOrigen 'SELECT COUNT(*) AS Lineas, COUNT(DISTINCT OrderID) AS Pedidos, SUM(CAST(Quantity AS bigint)) AS Unidades, SUM(CAST(UnitPrice AS float) * Quantity * (1 - CAST(Discount AS float))) AS Venta FROM dbo.[Order Details]')[0]
            $fuente = "base de origen $($cfg.BaseOrigen)"
        } else { Escribir-Log 'El origen no tiene dbo.[Order Details]; se usan los totales del informe' }
    }

    $controles = @()
    foreach ($k in 'Lineas', 'Pedidos', 'Unidades', 'Venta') {
        $tol = 0; $f = 'N0'
        if ($k -eq 'Venta') { $tol = 0.05; $f = 'N2' }
        $controles += [pscustomobject]@{
            Control = $k; Esperado = ([double]$e.$k).ToString($f, $cultura); Obtenido = ([double]$m.$k).ToString($f, $cultura)
            Ok = ([math]::Abs([double]$e.$k - [double]$m.$k) -le $tol)
        }
    }
    $r = (Consultar $cfg.BaseDatos "SELECT COUNT(*) AS N FROM $fact WHERE Cantidad IS NULL OR Cantidad <= 0 OR PrecioUnitario IS NULL OR PrecioUnitario < 0 OR Descuento IS NULL OR Descuento < 0 OR CAST(Descuento AS decimal(9,4)) > 0.25")[0].N
    $controles += [pscustomobject]@{ Control = 'Lineas fuera de las reglas de calidad'; Esperado = '0'; Obtenido = "$r"; Ok = ([int]$r -eq 0) }

    # 5. Venta por mes, usando la clave foranea FactVentas -> DimFecha
    $fk = Consultar $cfg.BaseDatos @"
SELECT TOP 1 QUOTENAME(COL_NAME(k.parent_object_id, k.parent_column_id)) AS ColFact,
       QUOTENAME(COL_NAME(k.referenced_object_id, k.referenced_column_id)) AS ColDim,
       QUOTENAME(OBJECT_SCHEMA_NAME(k.referenced_object_id)) + '.' + QUOTENAME(OBJECT_NAME(k.referenced_object_id)) AS Dim
FROM sys.foreign_key_columns k
WHERE k.parent_object_id = OBJECT_ID('$fact') AND OBJECT_NAME(k.referenced_object_id) = 'DimFecha'
"@
    $meses = @()
    if ($fk.Count -gt 0) {
        $j = $fk[0]
        $meses = Consultar $cfg.BaseDatos @"
SELECT YEAR(d.Fecha) AS Anio, MONTH(d.Fecha) AS Mes, COUNT(DISTINCT f.$pedido) AS Pedidos,
       SUM(CAST(f.PrecioUnitario AS float) * f.Cantidad * (1 - CAST(f.Descuento AS float))) AS Venta
FROM $fact f JOIN $($j.Dim) d ON f.$($j.ColFact) = d.$($j.ColDim)
GROUP BY YEAR(d.Fecha), MONTH(d.Fecha) ORDER BY Anio DESC, Mes DESC
"@
    } else { Escribir-Log 'Sin clave foranea a DimFecha; se omite la venta por mes' }

    # 6. Reporte HTML
    $malos = @($controles | Where-Object { -not $_.Ok }).Count
    if ($malos -eq 0) { $estado = 'Todo cuadra'; $color = '#0B5D2A' } else { $estado = "$malos control(es) con diferencias"; $color = '#D93025' }
    $filas = foreach ($x in $controles) {
        $v = 'Correcto'; if (-not $x.Ok) { $v = '<b style="color:#D93025">Revisar</b>' }
        "<tr><td>$(Html $x.Control)</td><td>$($x.Esperado)</td><td>$($x.Obtenido)</td><td>$v</td></tr>"
    }
    $filasMes = foreach ($x in $meses) {
        "<tr><td>$($x.Anio)-$(([int]$x.Mes).ToString('00'))</td><td>$($x.Pedidos)</td><td>$(([double]$x.Venta).ToString('N2', $cultura))</td></tr>"
    }
    $html = @"
<!DOCTYPE html><html lang="es"><head><meta charset="utf-8"><title>Control de ventas</title>
<style>body{font:16px Segoe UI,sans-serif;max-width:800px;margin:32px auto;padding:0 16px;color:#26323A}h1{color:$color}table{border-collapse:collapse;width:100%}td,th{border-bottom:1px solid #ccd5cc;padding:8px;text-align:left}</style></head><body>
<h1>$estado</h1><p>$(Get-Date -Format 'dd/MM/yyyy HH:mm') &middot; Comparado con: $(Html $fuente)</p>
<table><tr><th>Control</th><th>Esperado</th><th>Data Mart</th><th>Resultado</th></tr>$($filas -join '')</table>
<h2>Venta neta por mes</h2><table><tr><th>Mes</th><th>Pedidos</th><th>Venta neta</th></tr>$($filasMes -join '')</table>
<p>Caso de estudio con datos de Northwind; no son ventas reales de Tottus.</p></body></html>
"@
    $archivo = Join-Path $salida ('control_' + (Get-Date -Format 'yyyyMMdd_HHmm') + '.html')
    Set-Content -Path $archivo -Value $html -Encoding UTF8
    Escribir-Log "$estado. Reporte: $archivo"
    if ($malos -gt 0) { exit 1 }
    exit 0
} catch {
    Escribir-Log "ERROR: $($_.Exception.Message)"
    exit 2
}
