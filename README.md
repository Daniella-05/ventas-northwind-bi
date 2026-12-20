# Ventas Northwind: solución de BI de punta a punta

Solución de inteligencia de negocios que carga pedidos desde SQL Server, los organiza en un Data Mart, los presenta en Power BI y comprueba cada semana que las cifras coincidan con el origen.

> Proyecto académico del Grupo 5. Usa Tottus como caso de estudio y datos de ejemplo de Northwind. No contiene ventas reales ni tiene relación oficial con la empresa.

## Arquitectura

```mermaid
flowchart LR
    A[(Northwind<br>SQL Server)] --> B[ETL<br>SSIS]
    B --> C[(Data Mart<br>modelo estrella)]
    C --> D[Dashboard<br>Power BI]
    A --> E[Control semanal<br>PowerShell]
    C --> E
```

## Contenido

| Carpeta | Contenido |
| --- | --- |
| [`base-datos`](base-datos) | Script SQL del Data Mart |
| [`etl`](etl) | Proyecto de SSIS que valida y carga los datos |
| [`dashboard`](dashboard) | Proyecto de Power BI con 7 páginas |
| [`automatizacion`](automatizacion) | Control automático de datos en PowerShell |

## Resultados

| Indicador | Valor |
| --- | --- |
| Venta neta | 1 265 793,04 |
| Pedidos | 830 |
| Unidades | 51 317 |
| Líneas de venta | 2155 |

- De enero a abril de 1998 se vendió 120,72 % más que en los mismos meses de 1997.
- Beverages es la categoría con mayor venta: 21,16 % del total.
- Diez productos concentran el 44,16 % de la venta.

Los datos van de julio de 1996 a mayo de 1998.

## Cómo abrir el dashboard

Requiere Power BI Desktop y el Data Mart `DM_Ventas_Northwind_G5_Desarrollo` en SQL Server.

1. Descarga el repositorio y abre `dashboard/Tottus_Ventas_Dashboard.pbip`.
2. Si tu servidor no es `LAPTOP-SSM7CE5S\SQLEXPRESS`, cámbialo en **Transformar datos > Editar parámetros**.
3. Pulsa **Actualizar**.

## Nota sobre el ETL

El paquete no limpia `FactVentas` antes de cargarla. Ejecútalo sobre un Data Mart vacío, no sobre uno que ya tenga ventas.

## Tecnologías

SQL Server · SSIS · Power BI · DAX · PowerShell · Git
