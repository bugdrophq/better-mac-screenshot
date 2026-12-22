# Offline Mac QA

From the repository root, build both local tools with Xcode and run one session at a time.

```sh
scripts/qa build
id=$(uuidgen)
scripts/qa receiver "$id"
scripts/qa run "$id" --sample-editor
```

Check for **Test Inbox · Synthetic only** and **QA · Offline Receiver** before interacting. Never automate the normal app. The fixture-only Debug build has its own sandbox, exits without a UUID and simulates denied recording access. It uses session-specific preferences, pasteboard, inbox, exports and transfer files. A different app may still own the global shortcuts. Quit competing builds only when safe.

Save the sample, quit the test app and run `scripts/qa run "$id"` to reopen the same temporary inbox. Drag a prepared attachment to the receiver. Look for **Drop accepted** followed by **Reopened** and the expected dimensions or page count. Quit the receiver first. Relaunching it with `--reject` exercises refusal.

Quit both tools before running `scripts/qa clean "$id"`. Cleanup runs inside the QA sandbox and removes only that session. Keep the UUID until cleanup succeeds. Never clear an entire app container or change system permissions for this test.
