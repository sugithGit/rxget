## 0.0.1

- Analyzer plugin (`analysis_server_plugin`) with three warning rules:
  `getx_state_must_be_private`, `avoid_public_rx_declaration`,
  `avoid_rx_outside_getx_state`.
- Quick fixes for the first two rename the class or field to `_name`, along
  with every reference in the same library (part files included).
- Detection uses resolved types and only matches classes from `package:rxget`,
  so look-alike classes from your own code or other packages are not flagged.
  It falls back to the source text only when types do not resolve.
- The rules are light on the analysis server: one visit per class
  declaration, superclass-chain walks only, and no state kept between files.
