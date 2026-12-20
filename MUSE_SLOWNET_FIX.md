# v1.30.4 Muse slow-net / false not-signed-in fix

Live failure 2026-12-18: pill "Signed in" (any saved cookie) vs Test
"Not signed in" (15s probe, 12.6 KB/s net), batch fail with no error text.

- Single MuseAuthState for pill/Test/generation; cookies alone =
  "Session saved"; "Not signed in" only on login evidence; unconfirmed
  probe = checking/slow-net message.
- Probe 90s in-page, 3 attempts, fresh tab between, progress +
  diagnostics (cookies count, tab, path, composer, login, page size).
- Hidden tab: load cap 25s->180s, no_muse_tab retry to deadline,
  cookie read 8s->30s, museReset channel.
- Driver: composer wait 60s->180s, broader selectors, degenerate
  hidden-tab viewport tolerant visibility/image checks, login flag
  in composer failure. Generation timeout 8->10 min.
- Batch tile shows stage error text visibly (was tooltip-only).
