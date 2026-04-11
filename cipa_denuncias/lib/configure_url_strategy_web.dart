import 'package:flutter_web_plugins/url_strategy.dart';

/// Web: URLs sem `#` (necessário para deep links com Firebase Hosting).
void configureProductionUrlStrategy() {
  usePathUrlStrategy();
}
