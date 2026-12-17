SELECT
    p.ProductID,
    p.SKU,
    p.ProductName,
    specs.Brand,
    specs.Processor,
    CAST(specs.RAM_GB AS INT) AS RAM_GB,
    CAST(specs.Storage_GB AS INT) AS Storage_GB,
    p.UnitPrice
FROM Products p
CROSS APPLY OPENJSON(p.VariantSpecJSON)
WITH (
    Brand NVARCHAR(100) '$.brand',
    Processor NVARCHAR(150) '$.cpu.model',
    RAM_GB INT '$.memory.ram_gb',
    Storage_GB INT '$.storage.capacity_gb'
) AS specs
WHERE ISJSON(p.VariantSpecJSON) = 1
  AND specs.RAM_GB >= 16
ORDER BY specs.RAM_GB DESC, p.UnitPrice ASC;