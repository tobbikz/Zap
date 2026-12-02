SELECT 'foreign_keys' AS pragma,
       CAST((SELECT * FROM pragma_foreign_keys()) AS TEXT) AS value;
