# Push samples for the simulator

Payloads in the shape of contract §12, for `xcrun simctl push` (no Apple account needed). The ids match the
sample data (`-sample-data` launch argument); with a real server, replace `planId`/`thread-id` (and `target.id`)
with ids from your plans.

```sh
xcrun simctl push booted com.planplaytogether.app ios/PushSamples/chat.apns
```

Or drag a `.apns` file onto the simulator window. Allow notifications in the app first (Account → Notifications).
While the app is open a banner shows, except for a chat message of the chat on screen; tapping a notification opens
its screen.
