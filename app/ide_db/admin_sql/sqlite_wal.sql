SELECT 'wal_checkpoint' AS metric, (SELECT * FROM pragma_wal_checkpoint('PASSIVE')) AS value
UNION ALL SELECT 'journal_mode', (SELECT * FROM pragma_journal_mode())
UNION ALL SELECT 'wal_autocheckpoint', CAST((SELECT * FROM pragma_wal_autocheckpoint()) AS TEXT)
UNION ALL SELECT 'freelist_count', CAST((SELECT * FROM pragma_freelist_count()) AS TEXT);
