# React Native and Expo

The repo's existing way of doing each of these wins; these apply where it has none. They assume the New Architecture: React Native 0.82 or newer, Expo SDK 55 or newer. Check `package.json` first; on an older version FlashList 1 and Reanimated 3 APIs apply, and you say so. Check the Gesture Handler major on its own: Expo SDK 57 and older ship version 2.

## Structure

- Expo Router: the root `_layout.tsx` owns providers, fonts, and splash; each `_layout` owns one navigator. Screens never import the navigator. Route files in `app/` compose feature folders.
- `useLocalSearchParams`, not `useGlobalSearchParams` (it re-renders every background screen). Never name a param `screen`, `params`, `initial`, or `state`.
- `Stack.Protected` and `Tabs.Protected` gate navigation only; authorization is checked on the server.
- `<Link href>` for navigation, `router.*` only for conditional logic, typed routes on, never string-built paths.
- From Expo SDK 56, Expo Router does not depend on React Navigation: import from `expo-router/react-navigation`, `expo-router/js-tabs`, or `expo-router/js-stack`, never `@react-navigation/*`.
- Platform differences live in platform files (`.ios.tsx`, `.android.tsx`, `.native.tsx`, `.web.tsx`) or `Platform.select`; never `Platform.OS` branches in JSX beyond one attribute.

## Components

- `Pressable` for every touch target, never the core `Touchable*`. Targets reach 44 by 44 points on iOS and 48 by 48 dp on Android, through `hitSlop` if needed.
- `expo-image` with explicit dimensions and `contentFit`, never the core `Image`; `recyclingKey` inside recycled lists.
- Safe areas from `react-native-safe-area-context`, never hardcoded insets.
- Keyboard through `react-native-keyboard-controller`; the core `KeyboardAvoidingView` only where the repo already uses it.
- `useWindowDimensions`, never `Dimensions.get` inside a component.
- Never in new code, removed or deprecated in core: `ImageBackground` (a `View` with an absolute `expo-image`), `InteractionManager` (`requestIdleCallback`), `SafeAreaView`, `AsyncStorage`, `Clipboard`, `PushNotificationIOS`, `InputAccessoryView`, `StatusBar` `backgroundColor`.
- From React Native 0.87, never import from `react-native/Libraries/*`, and type refs with `ViewInstance` or `TextInputInstance`. `submitBehavior`, not `blurOnSubmit`. New icons come from `@react-native-vector-icons/*`, not the deprecated `@expo/vector-icons`, unless the repo already uses it.
- Styles in `StyleSheet.create` outside the component, or the repo's styling library.
- `allowFontScaling` stays on; `maxFontSizeMultiplier` caps growth only where layout would break.

## Forms

- There is no `<form action>` or `useFormStatus`. Use the repo's form library, else `useActionState` with the dispatch called inside `startTransition` from the submit handler.
- Submit is disabled while pending, errors show next to their field, and the keyboard never covers the focused input or the submit button.
- Each `TextInput` sets the `keyboardType`, `autoComplete`, `textContentType`, and `returnKeyType` that fit its data.

## Lists

- `FlashList` for any list that can grow: no size estimates, `keyExtractor` always, `getItemType` for mixed rows, `useRecyclingState` for per-item state, no `key` prop inside `renderItem`. `maintainVisibleContentPosition` is on by default; disable it when rows reorder.
- Chat and bidirectional infinite scroll use Legend List where the repo has it, without `inverted` tricks; adding it is a plan decision.
- `FlatList` only inside an existing list the task does not replace, with `keyExtractor`, memoized rows, and `getItemLayout` for fixed heights.
- Never a `ScrollView` with mapped children beyond a screen of rows.

## Animation and gestures

- Reanimated on the UI thread: worklets and shared values for gesture, scroll, and orchestrated animations; the CSS-style API (`animationName`, transitions) for state-driven ones. Never core `Animated` or JS timers for new animation.
- Never mutate a shared value inside `useAnimatedStyle`. Static styles stay in `StyleSheet.create` and merge as `[styles.box, animatedStyle]`.
- Back to React through `scheduleOnRN`; `runOnJS` is deprecated and only for a version without it. The function it calls is defined in React scope.
- Layout animation builders are created outside the component or in `useMemo`.
- Gesture Handler 3: hook gestures (`usePanGesture`, `useTapGesture`) composed with `useSimultaneousGestures` and friends. Version 2 has no such hooks: use `Gesture.Pan()` and `Gesture.Simultaneous()`. `GestureHandlerRootView` sits at the app root.

## Data and storage

- Secrets and tokens in `expo-secure-store` only. Keep values small and handle a rejected write: some iOS versions refuse values over about 2 KB. Never in MMKV, AsyncStorage, or `EXPO_PUBLIC_` variables.
- MMKV for hot synchronous reads (settings, flags, small caches), `expo-sqlite` for anything relational or large. Do not add AsyncStorage.
- From Expo SDK 58, `File.write()` in `expo-file-system` is async: await it.
- Native streams (BLE, sensors, location) subscribe in one place and unsubscribe on cleanup.

## Config and native

- `EXPO_PUBLIC_*` values ship in plain text, referenced as the literal `process.env.EXPO_PUBLIC_X`, never destructured. Everything else comes from `app.config.ts` through `expo-constants`, with no secrets in it; app code never imports the config file.
- Under CNG, `ios/` and `android/` are generated and never edited; native changes go through config plugins and `expo-build-properties`. Native modules use the Expo Modules API; Nitro or Turbo only for C++ or a measured hot path, and the plan says why.
- `expo-updates` settings, the `runtimeVersion` policy, and EAS profiles never change inside a feature ticket. A native change needs a new build, not an update.
- Development builds (`expo-dev-client`), not Expo Go, for any library with native code.

## Performance

- 16 ms per frame. Parsing, chart transforms, and crypto that a release build shows over budget move to a worklet, a worker, or native. Measure on a release build, never on dev.
- Screens load lazily, `inlineRequires` stays on, no module-level side effects. Check bundle growth with Expo Atlas when adding a dependency.
- Uncontrolled `TextInput` for fast typing; controlled only when every keystroke must drive state.

## Accessibility

- Every touchable has `accessibilityLabel` (or `aria-label`), a `role`, and its selected, checked, disabled, or expanded state. Decorative views get `accessibilityElementsHidden` and `importantForAccessibility="no"`.
- A row is one element (`accessible`) so the screen reader reads it once.
- Status changes announce through `AccessibilityInfo.announceForAccessibility` or `accessibilityLiveRegion`; after a screen change focus moves with `AccessibilityInfo.sendAccessibilityEvent(ref, 'focus')`.
- Respect `isReduceMotionEnabled`. Contrast 4.5:1 for text, 3:1 for UI.

## Testing

- React Native Testing Library: `userEvent` with fake timers for press. From version 14, `render`, `renderHook`, `fireEvent`, and `act` are async: await them.
- End-to-end through Maestro on a development build, with `testID` as the selector.
