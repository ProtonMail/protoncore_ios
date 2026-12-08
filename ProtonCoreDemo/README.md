# ProtonCore Demo

The demo opens on the Pass welcome screen from this checkout’s `ProtonCoreLoginUI` package. LoginUI handles navigation through sign-in and account creation. After sign-in, the demo displays the account and a sign-out button. The demo keeps the session in memory, so relaunching the app starts a fresh session.

## Run in Xcode

1. Open `ProtonCoreDemo/ProtonCoreDemo.xcodeproj`.
2. Select the **ProtonCoreDemo** scheme and an iOS 16 or newer simulator.
3. Press **⌘R**.

To build the simulator app from the repository root, run:

```sh
xcodebuild -project ProtonCoreDemo/ProtonCoreDemo.xcodeproj \
  -scheme ProtonCoreDemo -destination 'generic/platform=iOS Simulator' build
```

The demo defaults to the production Pass API. To use a test environment, set `DYNAMIC_DOMAIN` under **Edit Scheme → Run → Arguments → Environment Variables**. Enter the test environment's domain without a URL scheme or path. The home screen displays the active environment.

For SSO on a physical device, use a provisioning profile that authorizes the demo’s App ID for the `group.me.proton.protoncore.account` App Group. ProtonCore uses that group to store the SSO device secret in the Keychain.
