# test-prof: `let_it_be` / `before_all` build shared records once per group (rolled back after it) instead of once per example.
# Profilers run from env vars, e.g. FPROF=1 (factories), EVENT_PROF=sql.active_record (SQL time), TAG_PROF=type.
require "test_prof/recipes/rspec/before_all"
require "test_prof/recipes/rspec/let_it_be"
