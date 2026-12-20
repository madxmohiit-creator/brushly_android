import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

class BrushlyFontOption {
  const BrushlyFontOption({
    required this.family,
    required this.label,
    required this.category,
    this.isGoogleFont = false,
  });

  final String family;
  final String label;
  final String category;
  final bool isGoogleFont;
}

class BrushlyFonts {
  static const List<String> categories = [
    'All',
    'Offline',
    'Sans',
    'Serif',
    'Display',
    'Comic',
    'Script',
    'Mono',
  ];

  /// Basic SIL OFL 1.1 fonts compiled directly into the app (`assets/fonts/`).
  /// Always available immediately with zero network dependency.
  static const List<BrushlyFontOption> bundled = [
    BrushlyFontOption(family: 'Poppins', label: 'Poppins', category: 'Sans'),
    BrushlyFontOption(family: 'ClassicSerif', label: 'Classic Serif', category: 'Serif'),
    BrushlyFontOption(family: 'BebasNeue', label: 'Bebas Neue', category: 'Display'),
    BrushlyFontOption(family: 'Bangers', label: 'Bangers', category: 'Comic'),
    BrushlyFontOption(family: 'PatrickHand', label: 'Patrick Hand', category: 'Script'),
    BrushlyFontOption(family: 'Pacifico', label: 'Pacifico', category: 'Script'),
    BrushlyFontOption(family: 'JetBrainsMono', label: 'JetBrains Mono', category: 'Mono'),
  ];

  /// Advanced fonts fetched on demand via `google_fonts` (cached locally after first load).
  static const List<BrushlyFontOption> google = [
    // Sans
    BrushlyFontOption(family: 'Montserrat', label: 'Montserrat', category: 'Sans', isGoogleFont: true),
    BrushlyFontOption(family: 'Inter', label: 'Inter', category: 'Sans', isGoogleFont: true),
    BrushlyFontOption(family: 'Nunito', label: 'Nunito', category: 'Sans', isGoogleFont: true),
    BrushlyFontOption(family: 'Raleway', label: 'Raleway', category: 'Sans', isGoogleFont: true),
    BrushlyFontOption(family: 'Space Grotesk', label: 'Space Grotesk', category: 'Sans', isGoogleFont: true),
    BrushlyFontOption(family: 'DM Sans', label: 'DM Sans', category: 'Sans', isGoogleFont: true),
    BrushlyFontOption(family: 'Rubik', label: 'Rubik', category: 'Sans', isGoogleFont: true),
    // Serif
    BrushlyFontOption(family: 'Playfair Display', label: 'Playfair Display', category: 'Serif', isGoogleFont: true),
    BrushlyFontOption(family: 'Merriweather', label: 'Merriweather', category: 'Serif', isGoogleFont: true),
    BrushlyFontOption(family: 'Cinzel', label: 'Cinzel', category: 'Serif', isGoogleFont: true),
    BrushlyFontOption(family: 'Lora', label: 'Lora', category: 'Serif', isGoogleFont: true),
    BrushlyFontOption(family: 'Cormorant Garamond', label: 'Cormorant Garamond', category: 'Serif', isGoogleFont: true),
    BrushlyFontOption(family: 'Abril Fatface', label: 'Abril Fatface', category: 'Serif', isGoogleFont: true),
    // Display
    BrushlyFontOption(family: 'Anton', label: 'Anton', category: 'Display', isGoogleFont: true),
    BrushlyFontOption(family: 'Oswald', label: 'Oswald', category: 'Display', isGoogleFont: true),
    BrushlyFontOption(family: 'Archivo Black', label: 'Archivo Black', category: 'Display', isGoogleFont: true),
    BrushlyFontOption(family: 'Righteous', label: 'Righteous', category: 'Display', isGoogleFont: true),
    BrushlyFontOption(family: 'Black Ops One', label: 'Black Ops One', category: 'Display', isGoogleFont: true),
    BrushlyFontOption(family: 'Press Start 2P', label: 'Press Start 2P', category: 'Display', isGoogleFont: true),
    // Comic / Manga
    BrushlyFontOption(family: 'Comic Neue', label: 'Comic Neue', category: 'Comic', isGoogleFont: true),
    BrushlyFontOption(family: 'Luckiest Guy', label: 'Luckiest Guy', category: 'Comic', isGoogleFont: true),
    BrushlyFontOption(family: 'Permanent Marker', label: 'Permanent Marker', category: 'Comic', isGoogleFont: true),
    BrushlyFontOption(family: 'Fredoka', label: 'Fredoka', category: 'Comic', isGoogleFont: true),
    BrushlyFontOption(family: 'Creepster', label: 'Creepster', category: 'Comic', isGoogleFont: true),
    // Script / Handwriting
    BrushlyFontOption(family: 'Caveat', label: 'Caveat', category: 'Script', isGoogleFont: true),
    BrushlyFontOption(family: 'Dancing Script', label: 'Dancing Script', category: 'Script', isGoogleFont: true),
    BrushlyFontOption(family: 'Great Vibes', label: 'Great Vibes', category: 'Script', isGoogleFont: true),
    BrushlyFontOption(family: 'Satisfy', label: 'Satisfy', category: 'Script', isGoogleFont: true),
    BrushlyFontOption(family: 'Indie Flower', label: 'Indie Flower', category: 'Script', isGoogleFont: true),
    BrushlyFontOption(family: 'Shadows Into Light', label: 'Shadows Into Light', category: 'Script', isGoogleFont: true),
    // Mono
    BrushlyFontOption(family: 'Fira Code', label: 'Fira Code', category: 'Mono', isGoogleFont: true),
    BrushlyFontOption(family: 'Space Mono', label: 'Space Mono', category: 'Mono', isGoogleFont: true),
    BrushlyFontOption(family: 'Source Code Pro', label: 'Source Code Pro', category: 'Mono', isGoogleFont: true),
  ];

  static List<BrushlyFontOption> get all => [...bundled, ...google];

  static BrushlyFontOption findByFamily(String family, {required bool isGoogleFont}) {
    for (final f in all) {
      if (f.family == family && f.isGoogleFont == isGoogleFont) {
        return f;
      }
    }
    return BrushlyFontOption(
      family: family,
      label: family,
      category: 'Sans',
      isGoogleFont: isGoogleFont,
    );
  }

  static TextStyle resolveTextStyle({
    required String fontFamily,
    required bool isGoogleFont,
    required Color color,
    required double fontSize,
    required bool bold,
  }) {
    final weight = bold ? FontWeight.w700 : FontWeight.w400;
    final base = TextStyle(
      color: color,
      fontSize: fontSize,
      fontWeight: weight,
    );
    if (!isGoogleFont) {
      return base.copyWith(fontFamily: fontFamily);
    }
    try {
      return GoogleFonts.getFont(
        fontFamily,
        textStyle: base,
        color: color,
        fontSize: fontSize,
        fontWeight: weight,
      );
    } catch (_) {
      return base.copyWith(fontFamily: 'Poppins');
    }
  }

  static Future<void> ensureLoaded(BrushlyFontOption option) async {
    if (!option.isGoogleFont) return;
    try {
      final style = resolveTextStyle(
        fontFamily: option.family,
        isGoogleFont: true,
        color: const Color(0xFF000000),
        fontSize: 24,
        bold: false,
      );
      await GoogleFonts.pendingFonts([style]);
    } catch (_) {
      // Offline or unavailable: widget falls back cleanly to bundled Poppins.
    }
  }
}
