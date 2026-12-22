/// The short names the person gave stocks on 投資 (長按改名), by code: kept
/// by the app among its settings, on this phone; a listener added hears
/// each change.
abstract interface class ShortNamesKept {
  /// What the person calls [code]; null for the name it comes with.
  String? of(String code);

  /// Calls [code] by [name] from now on; null for the name it comes with.
  void keep(String code, String? name);

  void addListener(void Function() listener);

  void removeListener(void Function() listener);
}
