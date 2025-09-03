-- Esta lista de Queries no son las cargadas en Power BI, sino que ofrecen cálculos ya desde SQL

USE PortfolioProject;
GO
/*
-- Primera ojeada a las tablas: que se hayan importado bien, etc.
	-- Las primeras se han importado desde el asistente
SELECT *
FROM PortfolioProject..viviendaAlquiler;

SELECT *
FROM PortfolioProject..viviendaCompraventa;

SELECT *
FROM PortfolioProject..cpro;

SELECT *
FROM PortfolioProject..codccaa;

	-- Éstas se han importado desde código SQL (en fichero create_database.sql)
SELECT *
FROM PortfolioProject..preciosAlquilerProvincias;

SELECT *
FROM PortfolioProject..preciosAlquilerCCAA;

SELECT *
FROM PortfolioProject..gold_prices;

SELECT *
FROM PortfolioProject..silver_prices;

SELECT *
FROM PortfolioProject..platinum_prices;

	-- Éstas son views. Microsoft SQL Server Management no permite meter ORDER BY en views
SELECT * FROM PortfolioProject..gold_yearly_prices ORDER BY [year];
SELECT * FROM PortfolioProject..silver_yearly_prices ORDER BY [year];
SELECT * FROM PortfolioProject..platinum_yearly_prices ORDER BY [year];

SELECT * FROM PortfolioProject..gspc_yearly ORDER BY [year];
SELECT * FROM PortfolioProject..ixic_yearly ORDER BY [year];
SELECT * FROM PortfolioProject..msci_world_yearly ORDER BY [year];
*/

-- 1. Porcentaje crecimiento precio de compraventa

DECLARE @start_year AS INT;
SET @start_year = 2004;
DECLARE @end_year AS INT;
SET @end_year = 2024;

WITH cte AS(
	SELECT
		comunidad,
		provincia,
		[year],
		ROUND(SUM(valor_transacciones) / SUM(cantidad_transacciones),3) AS precio_por_transaccion
	FROM
		PortfolioProject..viviendaCompraventa
	WHERE
		[year] = @start_year
		OR [year] = @end_year
	GROUP BY
		comunidad, provincia, [year]
)
SELECT
	TRIM('"' FROM codccaa.ccaa) AS comunidad,
	TRIM('"' FROM cpro.litpro) AS provincia,
    cstart.precio_por_transaccion AS precio_inicial,
    cend.precio_por_transaccion AS precio_final,
    ROUND(cend.precio_por_transaccion *100 / cstart.precio_por_transaccion, 3) AS porcentaje_crecimiento
FROM
    cte AS cstart
JOIN
    cte AS cend
    ON cstart.provincia = cend.provincia
LEFT JOIN
	PortfolioProject..cpro AS cpro
	ON cpro.cpro = cstart.provincia
LEFT JOIN
	PortfolioProject..codccaa AS codccaa
	ON codccaa.cod = cstart.comunidad

WHERE
    cstart.[year] = @start_year
    AND cend.[year] = @end_year
ORDER BY
    porcentaje_crecimiento DESC;


-- 2. Indice de precios de vivienda compraventa, base en 2015, comparado con alquiler

WITH cte AS (
	SELECT
		comunidad,
		provincia,
		[year],
		ROUND(SUM(valor_transacciones) / SUM(cantidad_transacciones), 3) AS precio_por_transaccion
	FROM
		PortfolioProject..viviendaCompraventa
	WHERE
		[year] = 2015
		OR
		[year] = 2023
	GROUP BY
		comunidad, provincia, [year]
),
alquiler AS(
	SELECT
		provincia,
		[year],
		[ipva_2015_%]
	FROM
		PortfolioProject..viviendaAlquiler
	WHERE
		[year] = 2023
)
SELECT
	TRIM('"' FROM codccaa.ccaa) AS comunidad,
	TRIM('"' FROM cpro.litpro) AS provincia,
	c1.precio_por_transaccion AS precio_2015,
	c2.precio_por_transaccion AS precio_2023,
	ROUND(c2.precio_por_transaccion *100 / c1.precio_por_transaccion, 3) AS porcentaje_crecimiento_compraventa,
	c3.[ipva_2015_%] AS porcentaje_ipva
FROM
	cte c1
JOIN
	cte c2
	ON c1.provincia = c2.provincia
LEFT JOIN
	alquiler c3
	ON c2.provincia = c3.provincia
LEFT JOIN
	PortfolioProject..cpro AS cpro
	ON cpro.cpro = c1.provincia
LEFT JOIN
	PortfolioProject..codccaa AS codccaa
	ON codccaa.cod = c1.comunidad
WHERE
	c1.[year] = 2015
	AND
	c2.[year] = 2023;


	-- Comprobar si el ratio de subida de alquiler con datos de Ministerio de Fomento es igual al ipva que arroja el INE
	-- Comprobamos que no es así, y decidimos quedarnos con los valores del ministerio, porque dan los precios más desglosados, y no sólo un índice
WITH cte AS(
	SELECT
		cpro.cpro,
		cpro.litpro AS provincia,
		pap.[year],
		SUM(pap.alqm2_lv_m_vu) * SUM(pap.slvm2_m_vu) * 12 AS precio_alquiler_2015
	FROM
		cpro
	LEFT JOIN
		preciosAlquilerProvincias AS pap
		ON cpro.cpro = pap.cpro
	WHERE
		pap.[year] = 2015
	GROUP BY
		cpro.cpro, cpro.litpro, pap.[year]
),
cte2 AS(
	SELECT
		cpro.litpro AS provincia,
		pap.[year],
		SUM(pap.alqm2_lv_m_vu) * SUM(pap.slvm2_m_vu) * 12 AS precio_alquiler_2023
	FROM
		cpro
	LEFT JOIN
		preciosAlquilerProvincias AS pap
		ON cpro.cpro = pap.cpro
	WHERE
		pap.[year] = 2023
	GROUP BY
		cpro.litpro, pap.[year]
)
SELECT
	cte.provincia,
	FORMAT(ROUND(cte2.precio_alquiler_2023 *100 / cte.precio_alquiler_2015, 3), 'N3') AS ipva_ministerio,
	va.[ipva_2015_%] AS ipva_INE
FROM
	cte
JOIN
	cte2
	ON cte.provincia = cte2.provincia
LEFT JOIN
	PortfolioProject..viviendaAlquiler AS va
	ON va.provincia = cte.cpro
	AND va.[year] = cte2.[year];


-- 3. Precio medio de alquiler por año y comunidad + cuánto habrías ganado por alquiler + cuánto por alquiler + venta
	
DECLARE @base_year AS INT;
SET @base_year = (SELECT MIN([year]) FROM PortfolioProject..preciosAlquilerProvincias); -- El dato más antiguo de precio alquiler es 2011

WITH cte AS(
	SELECT
		comunidad,
		provincia,
		[year],
		ROUND(SUM(valor_transacciones) / SUM(cantidad_transacciones),2) AS precio_compraventa
	FROM
		PortfolioProject..viviendaCompraventa
	WHERE
		[year] >= @base_year
	GROUP BY
		comunidad, provincia, [year]
),
precio_base AS(
	SELECT
		comunidad,
		provincia,
		[year],
		ROUND(SUM(valor_transacciones) / SUM(cantidad_transacciones),2) AS precio_compraventa
	FROM
		PortfolioProject..viviendaCompraventa
	WHERE
		[year] = @base_year
	GROUP BY
		comunidad, provincia, [year]
)
SELECT
	codccaa.ccaa,
	cpro.litpro AS provincia,
	pap.[year],
	cte.precio_compraventa,
	cte.precio_compraventa * 20 / 100 AS [entrada_20%],
	FORMAT(ROUND(SUM(pap.alqm2_lv_m_vu) * SUM(pap.slvm2_m_vu) * 12, 2), 'N2') AS precio_alquiler,
	FORMAT(SUM(SUM(pap.alqm2_lv_m_vu) * SUM(pap.slvm2_m_vu) * 12) OVER (PARTITION BY(pap.cpro) ORDER BY pap.[year]), 'N2') AS alquiler_acumulado,
	FORMAT(ROUND((SUM(SUM(pap.alqm2_lv_m_vu) * SUM(pap.slvm2_m_vu) * 12) OVER (PARTITION BY(pap.cpro) ORDER BY pap.[year])) + cte.precio_compraventa - precio_base.precio_compraventa, 2), 'N2') AS ganancia_alquiler_y_venta,
	FORMAT(ROUND(((SUM(SUM(pap.alqm2_lv_m_vu) * SUM(pap.slvm2_m_vu) * 12) OVER (PARTITION BY(pap.cpro) ORDER BY pap.[year])) + cte.precio_compraventa - precio_base.precio_compraventa) *100 / precio_base.precio_compraventa, 2), 'N2') AS [%_ganancia_alquiler_y_venta]
FROM
	cpro
LEFT JOIN
	preciosAlquilerProvincias AS pap
	ON cpro.cpro = pap.cpro
LEFT JOIN
	cte
	ON cte.provincia = cpro.cpro
	AND cte.[year] = pap.[year]
LEFT JOIN
	codccaa
	ON codccaa.cod = cte.comunidad
LEFT JOIN
	precio_base
	ON precio_base.comunidad = codccaa.cod
	AND precio_base.provincia = cpro.cpro
GROUP BY
	codccaa.ccaa, cpro.litpro, pap.cpro, pap.[year], cte.precio_compraventa, precio_base.precio_compraventa
ORDER BY
	codccaa.ccaa, cpro.litpro, pap.[year];


-- 4. Materias primas y su rentabilidad
DECLARE @year_base AS INT;
SET @year_base = 1999; -- El más antiguo en el que en las 3 tablas tenemos datos en kg_eur

WITH materias_base AS (
	SELECT
		gold.[year] AS [year],
		gold.kg_eur AS oro_kg_eur,
		silver.kg_eur AS plata_kg_eur,
		platinum.kg_eur AS platino_kg_eur
	FROM
		PortfolioProject..gold_yearly_prices AS gold
	JOIN
		PortfolioProject..silver_yearly_prices AS silver
		ON gold.[year] = silver.[year]
	JOIN
		PortfolioProject..platinum_yearly_prices AS platinum
		ON gold.[year] = platinum.[year]
	WHERE
		gold.[year] = @year_base
)
SELECT
	gold.[year] AS [year],
	FORMAT(ROUND(gold.kg_eur, 3), 'N3') AS oro_kg_eur,
	FORMAT(ROUND(gold.kg_eur - mbase.oro_kg_eur, 3), 'N3') AS ganancia_oro,
	FORMAT(ROUND((gold.kg_eur - mbase.oro_kg_eur) * 100 / mbase.oro_kg_eur, 3), 'N3') AS [%_ganancia_oro],
	FORMAT(ROUND(silver.kg_eur, 3), 'N3') AS plata_kg_eur,
	FORMAT(ROUND(silver.kg_eur - mbase.plata_kg_eur, 3), 'N3') AS ganancia_plata,
	FORMAT(ROUND((silver.kg_eur - mbase.plata_kg_eur) * 100 / mbase.plata_kg_eur, 3), 'N3') AS [%_ganancia_plata],
	FORMAT(ROUND(platinum.kg_eur, 3), 'N3') AS platino_kg_eur,
	FORMAT(ROUND(platinum.kg_eur - mbase.platino_kg_eur, 3), 'N3') AS ganancia_platino,
	FORMAT(ROUND((platinum.kg_eur - mbase.platino_kg_eur) * 100 / mbase.platino_kg_eur, 3), 'N3') AS [%_ganancia_platino]
FROM
	PortfolioProject..gold_yearly_prices AS gold
JOIN
	PortfolioProject..silver_yearly_prices AS silver
	ON gold.[year] = silver.[year]
JOIN
	PortfolioProject..platinum_yearly_prices AS platinum
	ON gold.[year] = platinum.[year]
CROSS JOIN
	materias_base AS mbase
WHERE
	gold.[year] >= @year_base
ORDER BY
	gold.[year];


-- 5. Fondos y su rentabilidad
DECLARE @year AS int;
SET @year = (SELECT
				MIN([year])
			FROM
				PortfolioProject..gspc_yearly);

WITH precios_baseyear AS (
	SELECT
		gspcy.[year],
		gspcy.valor AS sp500_valor,
		ixicy.valor AS nasdaq_valor,
		msci_worldy.valor AS msci_world_valor
	FROM
		PortfolioProject..gspc_yearly AS gspcy
	JOIN
		PortfolioProject..ixic_yearly AS ixicy
		ON gspcy.[year] = ixicy.[year]
	JOIN
		PortfolioProject..msci_world_yearly AS msci_worldy
		ON gspcy.[year] = msci_worldy.[year]
	WHERE
		gspcy.[year] = @year
)
SELECT
	gspcy.[year],
	FORMAT(ROUND(((gspcy.valor - base.sp500_valor) * 100) /base.sp500_valor, 3), 'N3') AS sp500_rentabilidad,
	FORMAT(ROUND(((ixicy.valor - base.nasdaq_valor) * 100) /base.nasdaq_valor, 3), 'N3') AS nasdaq_rentabilidad,
	FORMAT(ROUND(((msci_worldy.valor - base.msci_world_valor) * 100) /base.msci_world_valor, 3), 'N3') AS msci_world_rentabilidad
FROM
	PortfolioProject..gspc_yearly AS gspcy
JOIN
	PortfolioProject..ixic_yearly AS ixicy
	ON gspcy.[year] = ixicy.[year]
JOIN
	PortfolioProject..msci_world_yearly AS msci_worldy
	ON gspcy.[year] = msci_worldy.[year]
CROSS JOIN
	precios_baseyear AS base
WHERE
	gspcy.[year] >= @year
ORDER BY
	gspcy.[year];


-- 6. IBI
WITH cte AS(
	SELECT
		[year],
		SUM(recibos_urbana) + SUM(recibos_rustica) AS recibos_totales
	FROM
		PortfolioProject..ibi
	GROUP BY
		[year]
)
SELECT
	litpro AS provincia,
	ibi.[year],
	(SUM(cuota_integra_urbana) + SUM(cuota_integra_rustica)) / (SUM(recibos_urbana) + SUM(recibos_rustica)) AS ibi_medio,
	(SUM(recibos_urbana) + SUM(recibos_rustica)) / SUM(recibos_totales) AS ponderacion
FROM
	PortfolioProject..ibi ibi 
LEFT JOIN
	PortfolioProject..cpro cpro
	ON cpro.cpro = ibi.cpro
LEFT JOIN
	cte
	ON cte.[year] = ibi.[year]
GROUP BY
	litpro, ibi.[year];