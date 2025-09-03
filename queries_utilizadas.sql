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

SELECT * FROM PortfolioProject..inflacion;

SELECT * FROM PortfolioProject..ibi;

SELECT * FROM PortfolioProject..vivienda_idealista;

	-- Éstas son views. Microsoft SQL Server Management no permite meter ORDER BY en views
SELECT * FROM PortfolioProject..gold_yearly_prices ORDER BY [year];
SELECT * FROM PortfolioProject..silver_yearly_prices ORDER BY [year];
SELECT * FROM PortfolioProject..platinum_yearly_prices ORDER BY [year];

SELECT * FROM PortfolioProject..gspc_yearly ORDER BY [year];
SELECT * FROM PortfolioProject..ixic_yearly ORDER BY [year];
SELECT * FROM PortfolioProject..msci_world_yearly ORDER BY [year];
*/


	-- Comprobar si el ratio de subida de alquiler con datos de Ministerio de Fomento es igual al ipva que arroja el INE
	-- Comprobamos que no es así, y decidimos quedarnos con los valores del ministerio, porque dan los precios más desglosados, y no sólo un índice
DECLARE @base_year AS INT;
SET @base_year = 2011;
DECLARE @end_year AS INT;
SET @end_year = 2023;


WITH alquiler_base AS(
	SELECT
		cpro.cpro,
		cpro.litpro AS provincia,
		pap.[year],
		SUM(pap.alqm2_lv_m_vu) * SUM(pap.slvm2_m_vu) * 12 AS precio_alquiler_base
	FROM
		PortfolioProject..cpro
	LEFT JOIN
		PortfolioProject..preciosAlquilerProvincias AS pap
		ON cpro.cpro = pap.cpro
	WHERE
		pap.[year] =  @base_year
	GROUP BY
		cpro.cpro, cpro.litpro, pap.[year]
),
end_year AS(
	SELECT
		cpro.litpro AS provincia,
		pap.[year],
		SUM(pap.alqm2_lv_m_vu) * SUM(pap.slvm2_m_vu) * 12 AS precio_alquiler_final
	FROM
		PortfolioProject..cpro
	LEFT JOIN
		PortfolioProject..preciosAlquilerProvincias AS pap
		ON cpro.cpro = pap.cpro
	WHERE
		pap.[year] =  @end_year
	GROUP BY
		cpro.litpro, pap.[year]
)
SELECT
	cte.provincia,
	FORMAT(ROUND(cte2.precio_alquiler_final *100 / cte.precio_alquiler_base, 3), 'N3') AS ipva_ministerio,
	va.[ipva_2015_%] AS ipva_INE
FROM
	alquiler_base cte
JOIN
	end_year cte2
	ON cte.provincia = cte2.provincia
LEFT JOIN
	PortfolioProject..viviendaAlquiler AS va
	ON va.provincia = cte.cpro
	AND va.[year] = cte2.[year];


-- 1. Precio medio de alquiler y compraventa vivienda por año y comunidad, con rentabilidad anual porcentual
	-- Elimino Navarra, Ceuta y Melilla por problemas con sus datos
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
)
SELECT
	codccaa.cod,
	cpro.cpro AS cpro,
	pap.[year],
	cte.precio_compraventa,
	(cte.precio_compraventa - LAG(cte.precio_compraventa) OVER(PARTITION BY(cte.provincia) ORDER BY cte.[year])) *100 / LAG(cte.precio_compraventa) OVER(PARTITION BY(cte.provincia) ORDER BY cte.[year]) AS variacion_anual_compraventa,
	cte.precio_compraventa * 20 / 100 AS [entrada_20%],
	SUM(pap.alqm2_lv_m_vu) * SUM(pap.slvm2_m_vu) * 12 AS precio_alquiler,
	(SUM(pap.alqm2_lv_m_vu) * SUM(pap.slvm2_m_vu) * 12 - LAG(SUM(pap.alqm2_lv_m_vu) * SUM(pap.slvm2_m_vu) * 12) OVER(PARTITION BY(pap.cpro) ORDER BY pap.[year])) *100 / LAG(SUM(pap.alqm2_lv_m_vu) * SUM(pap.slvm2_m_vu) * 12) OVER(PARTITION BY(pap.cpro) ORDER BY pap.[year]) AS ipva
FROM
	PortfolioProject..cpro
LEFT JOIN
	PortfolioProject..preciosAlquilerProvincias AS pap
	ON cpro.cpro = pap.cpro
LEFT JOIN
	cte
	ON cte.provincia = cpro.cpro
	AND cte.[year] = pap.[year]
LEFT JOIN
	PortfolioProject..codccaa
	ON codccaa.cod = cte.comunidad
WHERE
	cpro.litpro != 'Navarra'
	AND cpro.litpro != 'Ceuta'
	AND cpro.litpro != 'Melilla'
GROUP BY
	codccaa.cod, cpro.cpro, pap.cpro, pap.[year], cte.[year], cte.precio_compraventa, cte.provincia
ORDER BY
	codccaa.cod, cpro.cpro, pap.[year];



-- 2. Materias primas y su rentabilidad
SELECT
	gold.[year] AS [year],
	gold.kg_eur AS oro_kg_eur,
	(gold.kg_eur - LAG(gold.kg_eur) OVER(ORDER BY gold.[year])) * 100 / LAG(gold.kg_eur) OVER(ORDER BY gold.[year]) AS [%_ganancia_oro_eur],
	gold.usd_per_kg AS oro_kg_usd,
	(gold.usd_per_kg - LAG(gold.usd_per_kg) OVER(ORDER BY gold.[year])) * 100 / LAG(gold.usd_per_kg) OVER(ORDER BY gold.[year]) AS [%_ganancia_oro_usd],
	silver.kg_eur AS plata_kg_eur,
	(silver.kg_eur - LAG(silver.kg_eur) OVER(ORDER BY silver.[year])) * 100 / LAG(silver.kg_eur) OVER(ORDER BY silver.[year]) AS [%_ganancia_plata_eur],
	silver.usd_per_kg AS plata_kg_usd,
	(silver.usd_per_kg - LAG(silver.usd_per_kg) OVER(ORDER BY silver.[year])) * 100 / LAG(silver.usd_per_kg) OVER(ORDER BY silver.[year]) AS [%_ganancia_plata_usd],
	platinum.kg_eur AS platino_kg_eur,
	(platinum.kg_eur - LAG(platinum.kg_eur) OVER(ORDER BY platinum.[year])) * 100 / LAG(platinum.kg_eur) OVER(ORDER BY platinum.[year]) AS [%_ganancia_platino_eur],
	platinum.usd_per_kg AS platino_kg_usd,
	(platinum.usd_per_kg - LAG(platinum.usd_per_kg) OVER(ORDER BY platinum.[year])) * 100 / LAG(platinum.usd_per_kg) OVER(ORDER BY platinum.[year]) AS [%_ganancia_platino_usd]
FROM
	PortfolioProject..gold_yearly_prices AS gold
JOIN
	PortfolioProject..silver_yearly_prices AS silver
	ON gold.[year] = silver.[year]
JOIN
	PortfolioProject..platinum_yearly_prices AS platinum
	ON gold.[year] = platinum.[year]
ORDER BY
	gold.[year];


-- 3. Fondos y su rentabilidad anual
SELECT
	gspcy.[year],
	gspcy.valor AS sp500_valor,
	(gspcy.valor - LAG(gspcy.valor) OVER(ORDER BY gspcy.[year])) * 100 / LAG(gspcy.valor) OVER(ORDER BY gspcy.[year]) AS [sp500_rentabilidad_%],
	ixicy.valor AS nasdaq_valor,
	(ixicy.valor - LAG(ixicy.valor) OVER(ORDER BY ixicy.[year])) *100 / LAG(ixicy.valor) OVER(ORDER BY ixicy.[year]) AS [nasdaq_rentabilidad_%],
	msci_worldy.valor AS msci_world_valor,
	(msci_worldy.valor - LAG(msci_worldy.valor) OVER(ORDER BY msci_worldy.[year])) * 100 / LAG(msci_worldy.valor) OVER(ORDER BY msci_worldy.[year]) AS [msci_world_rentabilidad_%]
FROM
	PortfolioProject..gspc_yearly AS gspcy
JOIN
	PortfolioProject..ixic_yearly AS ixicy
	ON gspcy.[year] = ixicy.[year]
JOIN
	PortfolioProject..msci_world_yearly AS msci_worldy
	ON gspcy.[year] = msci_worldy.[year]
ORDER BY
	gspcy.[year];

	-- 4. Inflación
SELECT * FROM PortfolioProject..inflacion;


	-- 5. IBI

SELECT
	viviendaCompraventa.comunidad AS codccaa,
	ibi.cpro AS cpro,
	ibi.[year],
	SUM(recibos_urbana) + SUM(recibos_rustica) AS recibos,
	SUM(cuota_integra_urbana) + SUM(cuota_integra_rustica) AS cuota_integra
FROM
	PortfolioProject..ibi
LEFT JOIN
	PortfolioProject..cpro cpro
	ON cpro.cpro = ibi.cpro
LEFT JOIN
	PortfolioProject..viviendaCompraventa
	ON viviendaCompraventa.provincia = cpro.cpro
WHERE
	cpro.litpro != 'Navarra'
	OR cpro.litpro != 'Ceuta'
	OR cpro.litpro != 'Melilla'
GROUP BY
	viviendaCompraventa.comunidad, ibi.cpro, ibi.[year]
ORDER BY
	[year], ibi.cpro;


	-- 6. Vivienda del portal Idealista (algún dato -pocos- ha sido añadido de Fotocasa o Hacienda)
WITH supf AS (
SELECT
	TRY_CAST(codccaa AS INT) AS codccaa,
	AVG(slvm2_m_vu) AS m2
FROM
	PortfolioProject..preciosAlquilerCCAA
GROUP BY
	codccaa
)

SELECT
	vivienda_idealista.codccaa,
	[year],
	COALESCE(precio_alquiler_eur_m2_idealista, precio_alquiler_eur_m2_hacienda) AS precio_alquiler_eur_m2,
	precio_compraventa_eur_m2_idealista,
	COALESCE(precio_alquiler_eur_m2_idealista, precio_alquiler_eur_m2_hacienda) * supf.m2 * 12 AS precio_alquiler,
	precio_compraventa_eur_m2_idealista * supf.m2 AS precio_compraventa,
	supf.m2
FROM
	PortfolioProject..vivienda_idealista
LEFT JOIN
	supf
	ON supf.codccaa = vivienda_idealista.codccaa
WHERE
	cpro = 'promedio_comunidad'
	AND vivienda_idealista.codccaa != '15' -- quitar Navarra
	AND vivienda_idealista.codccaa != '16' -- quitar País Vasco
	AND vivienda_idealista.codccaa != '18' -- quitar Ceuta
	AND vivienda_idealista.codccaa != '19'; -- quitar Melilla