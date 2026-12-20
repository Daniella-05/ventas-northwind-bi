# Control automático de ventas (Northwind)

Scripts de PowerShell que comprueban si un Data Mart de ventas coincide con su base de origen y generan un reporte HTML.

> Proyecto académico con datos de Northwind. No usa ventas reales de Tottus ni tiene relación oficial con la empresa.

## El problema

El dashboard de Power BI muestra lo que hay en el Data Mart. Si la carga pierde o duplica ventas, el dashboard muestra cifras incorrectas sin avisar. Este control busca esas diferencias.

## Cómo funciona

```mermaid
flowchart LR
    T[Programador de tareas] --> V[Validar-Ventas.ps1]
    V -.opcional.-> S[Paquete SSIS]
    O[(Base de origen)] --> V
    D[(Data Mart)] --> V
    V --> R[Reporte HTML]
    V --> H[Historial]
```

1. El Programador de tareas de Windows inicia el script cada lunes a las 7:40.
2. El script lee el servidor y las bases de datos en `config.json`.
3. Si se configuró un paquete SSIS, lo ejecuta para cargar los datos.
4. Calcula los totales del origen y del Data Mart, y los compara.
5. Cuenta las líneas con datos fuera de las reglas de calidad.
6. Guarda un reporte HTML y una línea en el historial.

## Qué comprueba

| Control | Regla |
| --- | --- |
| Líneas, pedidos y unidades | Iguales en el origen y el Data Mart |
| Venta neta | Diferencia máxima de 0,05 por redondeo |
| Calidad | Cantidad mayor que 0, precio no negativo y descuento entre 0 y 0,25 |

Venta neta = precio unitario × cantidad × (1 − descuento)

Si la base de origen no tiene la tabla `Order Details`, compara con los totales de referencia: 2155 líneas, 830 pedidos, 51 317 unidades y 1 265 793,04 de venta neta.

## Archivos

| Archivo | Función |
| --- | --- |
| `Validar-Ventas.ps1` | Consulta, compara y crea el reporte |
| `Programar-Tarea.ps1` | Crea la tarea semanal en Windows |
| `config.ejemplo.json` | Plantilla de configuración |

## Uso

Requiere Windows, PowerShell 5.1, SQL Server y un usuario de Windows con permiso de lectura en ambas bases.

1. Copia `config.ejemplo.json` como `config.json` e indica tu servidor. Las barras van dobles: `".\\SQLEXPRESS"`.
2. Ejecuta la validación:

   ```powershell
   Get-ChildItem *.ps1 | Unblock-File
   powershell -ExecutionPolicy RemoteSigned -File .\Validar-Ventas.ps1
   ```

3. Abre el HTML creado en la carpeta `reportes`.
4. Si el resultado es correcto, programa la tarea:

   ```powershell
   powershell -ExecutionPolicy RemoteSigned -File .\Programar-Tarea.ps1
   ```

## Códigos de salida

| Código | Significado |
| --- | --- |
| 0 | Todo cuadra |
| 1 | Hay diferencias |
| 2 | Error de ejecución |

## Limitaciones

- No actualiza el archivo de Power BI.
- No envía avisos por correo: hay que abrir el reporte o el historial.
- La tarea requiere que la sesión de Windows esté iniciada.
- El paquete SSIS está desactivado por defecto. Antes de activarlo, comprueba que no duplique los datos en `FactVentas`.
