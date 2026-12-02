SELECT database, table, elapsed, progress, num_parts, is_mutation,
  total_size_bytes_compressed, bytes_read_uncompressed
FROM system.merges
ORDER BY elapsed DESC
LIMIT 50;
