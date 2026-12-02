SELECT 'journal_mode' AS pragma, (SELECT * FROM pragma_journal_mode()) AS value
UNION ALL SELECT 'foreign_keys', CAST((SELECT * FROM pragma_foreign_keys()) AS TEXT)
UNION ALL SELECT 'synchronous', CAST((SELECT * FROM pragma_synchronous()) AS TEXT);
