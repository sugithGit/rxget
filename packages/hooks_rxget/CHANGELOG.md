## 0.0.1

* Initial release of `hooks_rxget` with support for `rxget` state management via Flutter Hooks.

## 0.0.2

* Updated the `rxget` dependency to `^1.0.0`.

## 0.0.3

* Requires `rxget: ^2.0.0`.
* `useGetIn` follows rxget 2.0.0 scoped ownership: when several widgets use the
  same scoped controller, it is deleted when the last of them unmounts.
* `Service? s = useGetIn(...)` (nullable type argument) now resolves the
  registered instance.
