# v1.30.10 wrong-image root cause + fix

Live: Christmas pudding generated in Muse, app returned the same
brown bag twice (v1.30.8 + v1.30.9 new-chat build).

## Where the bug is (code evidence)
Capture, not pipeline. museWait accepted ANY fresh-URL large image
outside header/nav/aside/footer: home/new-chat suggestion art was
explicitly allowed on the root route (museChatState empty check),
snapshot exclusion was exact URL strings (signed-token/srcset
variant of the same bag reads as "new"), ranking msg=-1 for all
candidates on the real page (no data-testid message ancestor), and
acceptance needed only 2 stable polls (~1.4s) with no generation
lifecycle evidence. So the bag could win before generation finished.

Pipeline traced clean: crop/fit are local from captured bytes;
ExtensionUpscaler uploads crop bytes and polls delivery for the
public_id from THAT upload response; LocalImageServer.save uses a
random filename; batch tile shows result.imageUrl/localBytes. No
demo/sample/fallback image anywhere in lib/.

## Fix
- Capture only images after our prompt bubble in DOM order, in the
  reply flow, never chrome/composer/sidebar/home art. No fallback.
- Normalized URL identity (origin+path) for snapshot exclusion.
- Lifecycle: candidate present at wait start before generating was
  seen = permanent suspect (carried across chunks); no acceptance
  in first 8s; later in-reply appearance counts as evidence.
- Recovery confined to this chat's reply (prompt head + suspects).
- Diagnostics: outsideReply/bubble/captured/generating/elapsed in
  wait diag; batch tile shows raw|crop|up|fit size+dims+hash trace
  plus capture diag, pinpointing any future stage swap.
