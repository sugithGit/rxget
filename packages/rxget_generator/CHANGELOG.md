## 1.0.3

* Supports `analyzer` 14 and `build` 5 (constraints now `analyzer >=10.0.0 <15.0.0`,
  `build >=4.0.4 <6.0.0`, `source_gen >=4.1.2 <5.0.0`). The lower bounds now
  match the oldest versions that actually resolve together; the previous
  `build >=2.4.0` / `source_gen >=3.2.0` floors could never be selected with
  `analyzer >=10`.
* Dev dependencies updated (`build_runner` ^2.17.1, `build_test` ^3.5.23,
  `source_gen_test` ^1.4.2, `test` ^1.33.0).
* Generated code is unchanged.

## 1.0.2

* Release metadata and dependency alignment for the current rxget/rxget_annotation package set.
* Updated generator package references to the published annotation package.

## 1.0.1

* Broaden analyzer and build runner constraints for better ecosystem compatibility.

## 1.0.0+2

* Migrate to new Dart analyzer element model APIs.
* Add documentation for public APIs and classes.
* Fix repository and homepage URL.
* Add working example.

## 0.0.1

* Initial release. Generates safe `_State` classes with properly closing `.obs` fields and exposes clean public APIs.
