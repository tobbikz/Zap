SELECT CONCAT(CONSTRAINT_NAME, '|', CHECK_CLAUSE)
FROM information_schema.check_constraints
WHERE CONSTRAINT_SCHEMA = '{schema}' ORDER BY 1
