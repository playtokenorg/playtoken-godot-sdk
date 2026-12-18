# PlayToken for Godot

The PlayToken Godot 4.7 addon is available under the MIT license. Use the [latest GitHub release](https://github.com/playtokenorg/playtoken-godot-sdk/releases/latest) to download the versioned ZIP and checksum.

1. Extract `addons/playtoken/` into your Godot project.
2. In **Project > Project Settings > Globals > Autoload**, add `res://addons/playtoken/playtoken.gd` as `PlayToken`. You can also instantiate the script and add it to the scene tree.
3. To upgrade, replace `addons/playtoken/` with the folder from the new release and test your game.

Use the API origin and channel publishable key supplied for your game. Start with a Points Test channel. For Android exports, enable the `INTERNET` permission. Verify each exported target separately.

## Connect from the editor

Turn on the addon under **Project > Project Settings > Plugins** and click **Connect PlayToken** in the **PlayToken** dock. Check that your browser shows the same code, pick or create the game and click **Approve**. The dock saves a one-use capture code in `.godot/playtoken_test_capture`, which never ships in an export. Press Play: the `PlayTokenAuto` autoload starts a test capture, sends `session_start` and forwards `PlayTokenAuto.track` calls, and the dock shows **Connected** when the first event arrives.

### Choose the server

The dock connects to Production unless you change it. Under **Server** at the bottom of the dock, choose **Staging** for `https://staging-api.playtoken.io` or **Custom** for another address, such as `http://localhost:8080` for a local stack. Custom accepts an `https://` origin or `http://localhost:<port>` and `http://127.0.0.1:<port>`. The choice is saved in **Project Settings > PlayToken**, and Connect uses it. If you change the server after connecting, click **Connect again** to link the project there. The `PLAYTOKEN_API_URL` environment variable overrides the choice for scripted runs.

## Shipping a release export

Connect PlayToken saves the channel's Test key and, when available, its Live key under **Project Settings > PlayToken**. The `PlayTokenAuto` autoload uses the Live key for release exports (**Export With Debug** off) and the Test key for editor runs and debug exports.

The editor plugin warns in the editor Output and headless export log if a connected project has no Live key, the Live setting in `project.godot` contains a Test key, or exported text files contain Test keys. It reports up to five files. A release export without a Live key does not start PlayToken, and the autoload logs `[PlayToken] No Live key is set, so PlayToken did not start`. A debug run with no Test key logs the same warning for the Test key. Check **Studio > Keys**, then click **Connect again** in the PlayToken dock to save the Live key.

## Capture a gameplay event

Start a Test Capture in the PlayToken creator dashboard. Pass its one-use code to your debug setup.

```gdscript
func pair_playtoken(code: String) -> Dictionary:
	var started := await PlayToken.start({
		"api_base_url": "https://api.example.com",
		"publishable_key": "pt_pk_test_REPLACE_ME",
		"mode": "capture",
	})
	if not started.ok:
		return started
	return await PlayToken.start_test_capture(code)

func on_target_hit() -> void:
	PlayToken.track("target.hit", {"zone": "bullseye"})
```

Call `await PlayToken.flush()` to see ordered acknowledgements. Open the paired run in the creator dashboard to inspect the event and preview quest matches. `stop_test_capture()` clears the local pairing and its memory-only events. Stop the run in the dashboard to revoke its capture token. Capture has no effect on player balances.

## Link players and read rewards

Start a client in `linked` mode. If storage is persistent and a player approved this game on an earlier launch, `start` restores that player's session and saved events, and `PlayToken.player_id()` returns their id without a new approval. The returned ID is scoped to the game. When `player_id()` is empty, call `await PlayToken.begin_sign_in()`. Display its `value.code` and `value.verificationUrl`. After showing those details, call `await PlayToken.complete_sign_in()` to poll until approval, decline or expiry. Use `cancel_sign_in()` when the player closes the prompt. `begin_sign_in()` returns `invalid_session_state` while a player is signed in.

```gdscript
func connect_player() -> void:
	await PlayToken.start({
		"api_base_url": "https://api.example.com",
		"publishable_key": "pt_pk_test_REPLACE_ME",
		"mode": "linked",
	})
	if PlayToken.player_id().is_empty():
		show_sign_in_prompt()
```

After approval, `await PlayToken.rewards()` returns the balance. Keep amounts as strings. `await PlayToken.catalog()` lists available SKUs and prices. `await PlayToken.buy_item(item_id, idempotency_key)` buys a SKU at its server-set price. Reuse the key when you retry. `await PlayToken.items()` lists owned SKUs with their purchase counts. `spend_points(amount, idempotency_key, reason)` is deprecated in favor of `buy_item`. Use the catalog SKU as `reason` and its exact price as `amount`. `await PlayToken.portal_link()` returns the hosted portal destination. Call `await PlayToken.sign_out()` to clear the current player, erase the saved session and revoke it on the server. Flush first if you want to send pending events before signing out.

While no player is signed in, `track` drops the event and returns an empty string. With `debug` on, it logs that no linked player is signed in.

Client events use trust level 1. A funded Coin quest requires gameplay verified and submitted by your own trusted game backend.

## Options and limits

| Option | Default |
| --- | --- |
| `api_base_url` | `https://api.playtoken.io` placeholder. Supply your assigned HTTPS origin. Plain HTTP is limited to an explicit localhost or 127.0.0.1 port. |
| `mode` | `linked`. Use `capture` for Test Capture. `legacy` is for local guest fixtures. |
| `flush_at` | 20 events, configurable from 1 to 50. |
| `flush_interval` | 10 seconds, minimum 0.1 seconds. |
| `max_attempts` | 8 per delivery window, configurable from 1 to 8. |
| `retry_base` | 0.5 seconds, configurable from 0.01 to 30 seconds. Full jitter is capped at 30 seconds and the server's `Retry-After` takes precedence. A `Retry-After` longer than 30 seconds ends the flush at once and keeps the batch, and later flushes in the same run do not send it before that time. |
| `persist_queue` | `true` for linked events on hosts that allow persistence. Capture and local guest events stay in memory. This setting controls events only. |
| `shared_origin` | Omit it for web host detection. Set `true` for memory-only sessions and events, or `false` for normal storage. |
| `queue_directory` | `user://`. Holds the saved queue and linked session. An override must name an existing writable directory. |
| `debug` | `false`. Debug logs report dropped input without printing payloads or credentials. |

`track(name, properties)` returns a UUIDv7 immediately or an empty string when the event is dropped. The name must be 1 to 100 characters. Properties must be a JSON object of at most 8,192 serialized bytes and at most 32 levels deep. Each client holds up to 500 events including the current batch. It drops the oldest waiting event when the queue is full. Up to 50 events share one request, with one events request in flight, eight HTTP requests total, a 512 KiB response cap and a 30-second request timeout.

Calls that report an outcome return `{ "ok": true, "value": ... }` on success, or `{ "ok": false, "code": "...", "status": ... }` on failure. A successful call with no payload may omit `value`. Local codes include `invalid_key`, `invalid_url`, `invalid_version`, `invalid_mode`, `invalid_code`, `invalid_session_state`, `invalid_response`, `busy`, `network_error`, `disabled` and `expired_token`. An HTTP failure can include the server's error code, a `trace_id` and `retry_after` in seconds. While a `Retry-After` over 30 seconds is pending, `flush()` returns at once with the error that set it and the seconds left in `retry_after`. A 426 stops requests for this client instance.

Catalog and purchase errors include `unknown_item` for a missing SKU, `price_mismatch` for a legacy amount that differs from the catalog price, `item_limit_reached` for a purchase limit, `item_unavailable` for an item outside its availability, `insufficient_points` for a low balance, and `idempotency_key_used` when a key already belongs to a different spend.

## Shared-origin web exports

Other games on a shared origin can read browser storage and use any session tokens they find. Godot detects `itch.zone`, `hwcdn.net`, `itch.io`, `ungrounded.net`, `newgrounds.com`, `gamejolt.net`, `gamejolt.com` and their subdomains in web exports, keeps the session and events in memory and warns once. Use `is_shared_origin()` to check the active mode and `shared_origin` to override detection. Prompt guests to link a PlayToken account or email before they build up a balance.

On a shared origin, the SDK moves a session saved by an earlier version into memory and deletes it from default storage.

With persistent storage, linked events are saved after tracking and on pause, focus loss and shutdown. The saved queue keeps up to the newest 256 KiB per player. The linked session is saved after approval and after every token refresh, in a file for this API origin and key. The next `start` restores it, restores that player's saved queue and sends it. `sign_out()` erases the saved session and that player's saved queue. A refresh the server refuses with 401 erases the saved session but keeps the saved queue, which resumes if the same player approves again. The saved session holds the player's refresh token unencrypted, so anyone who can read the game's user data on the device can act as that player in this game until the session expires or the player signs out. A crash before a save completes can lose recent events. Opt-out via `set_enabled(false)` clears the queue and saved queues for this project and key but keeps the session. `shutdown()` saves eligible events and cancels work without waiting for the network. Use a fresh instance to change modes.
