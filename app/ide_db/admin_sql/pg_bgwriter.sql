-- PG17+ moved checkpoint counters to pg_stat_checkpointer; bgwriter kept clean/alloc.
SELECT
  c.num_timed AS checkpoints_timed,
  c.num_requested AS checkpoints_req,
  c.write_time AS checkpoint_write_time,
  c.sync_time AS checkpoint_sync_time,
  c.buffers_written AS buffers_checkpoint,
  b.buffers_clean,
  b.maxwritten_clean,
  b.buffers_alloc,
  b.stats_reset
FROM pg_stat_bgwriter b
CROSS JOIN pg_stat_checkpointer c;
