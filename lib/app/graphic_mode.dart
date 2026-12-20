enum GraphicMode {
  lite,
  medium,
  liquidGlass;

  static GraphicMode fromStorage(String? value) {
    for (final mode in values) {
      if (mode.name == value) return mode;
    }
    return medium;
  }
}
