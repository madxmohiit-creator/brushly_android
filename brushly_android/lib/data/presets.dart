import 'dart:ui' as ui;
import '../models/studio_models.dart';

const List<StudioBlendMode> kBlendModes = [
  StudioBlendMode('normal', 'Normal', ui.BlendMode.srcOver),
  StudioBlendMode('multiply', 'Multiply', ui.BlendMode.multiply),
  StudioBlendMode('screen', 'Screen', ui.BlendMode.screen),
  StudioBlendMode('overlay', 'Overlay', ui.BlendMode.overlay),
  StudioBlendMode('darken', 'Darken', ui.BlendMode.darken),
  StudioBlendMode('lighten', 'Lighten', ui.BlendMode.lighten),
  StudioBlendMode('colorDodge', 'Color Dodge', ui.BlendMode.colorDodge),
  StudioBlendMode('colorBurn', 'Color Burn', ui.BlendMode.colorBurn),
  StudioBlendMode('hardLight', 'Hard Light', ui.BlendMode.hardLight),
  StudioBlendMode('softLight', 'Soft Light', ui.BlendMode.softLight),
  StudioBlendMode('difference', 'Difference', ui.BlendMode.difference),
  StudioBlendMode('exclusion', 'Exclusion', ui.BlendMode.exclusion),
  StudioBlendMode('hue', 'Hue', ui.BlendMode.hue),
  StudioBlendMode('saturation', 'Saturation', ui.BlendMode.saturation),
  StudioBlendMode('color', 'Color', ui.BlendMode.color),
  StudioBlendMode('luminosity', 'Luminosity', ui.BlendMode.luminosity),
];

ui.BlendMode resolveBlendMode(String id) {
  for (final m in kBlendModes) {
    if (m.id == id) return m.mode;
  }
  return ui.BlendMode.srcOver;
}

const List<int> kDpiOptions = [150, 300, 350];

const List<CanvasPreset> kCanvasPresets = [
  // Illustration
  CanvasPreset(id: 'custom', label: 'Custom', group: 'illustration', width: 1200, height: 1200, dpi: 150),
  CanvasPreset(id: 'sq1k', label: '1 : 1 (1K)', group: 'illustration', width: 1024, height: 1024, dpi: 150),
  CanvasPreset(id: 'sq2k', label: '1 : 1 (2K)', group: 'illustration', width: 2048, height: 2048, dpi: 150),
  CanvasPreset(id: 'sq4k', label: '1 : 1 (4K)', group: 'illustration', width: 4096, height: 4096, dpi: 300),
  CanvasPreset(id: 'p34', label: '3 : 4 Portrait (2K)', group: 'illustration', width: 1536, height: 2048, dpi: 150),
  CanvasPreset(id: 'l43', label: '4 : 3 Landscape (2K)', group: 'illustration', width: 2048, height: 1536, dpi: 150),
  CanvasPreset(id: 'p916', label: '9 : 16 Tall (2K)', group: 'illustration', width: 1080, height: 1920, dpi: 150),
  CanvasPreset(id: 'vertical', label: 'Webtoon Strip', group: 'illustration', width: 800, height: 2560, dpi: 150),
  CanvasPreset(id: 'stamp', label: 'Chat Stamp / Sticker', group: 'illustration', width: 512, height: 512, dpi: 150),

  // Social Media
  CanvasPreset(id: 'ig_sq', label: 'Instagram Post (1:1)', group: 'social', width: 1080, height: 1080, dpi: 150),
  CanvasPreset(id: 'ig_port', label: 'Instagram Portrait (4:5)', group: 'social', width: 1080, height: 1350, dpi: 150),
  CanvasPreset(id: 'ig_story', label: 'Story / Reel / TikTok', group: 'social', width: 1080, height: 1920, dpi: 150),
  CanvasPreset(id: 'x_header', label: 'X / Twitter Header', group: 'social', width: 1500, height: 500, dpi: 150),
  CanvasPreset(id: 'x_post', label: 'X / Twitter Post', group: 'social', width: 1600, height: 900, dpi: 150),
  CanvasPreset(id: 'pin_pin', label: 'Pinterest Pin (2:3)', group: 'social', width: 1000, height: 1500, dpi: 150),
  CanvasPreset(id: 'fb_cover', label: 'Facebook Cover', group: 'social', width: 1640, height: 924, dpi: 150),
  CanvasPreset(id: 'avatar', label: 'Profile Avatar (HD)', group: 'social', width: 1000, height: 1000, dpi: 150),

  // Devices & Wallpapers
  CanvasPreset(id: 'hd', label: 'Phone HD+ (Tall)', group: 'device', width: 1080, height: 2340, dpi: 150),
  CanvasPreset(id: 'phone_fhd', label: 'Phone 1080p', group: 'device', width: 1080, height: 1920, dpi: 150),
  CanvasPreset(id: 'phone_qhd', label: 'Phone QHD+', group: 'device', width: 1440, height: 3200, dpi: 300),
  CanvasPreset(id: 'tablet_p', label: 'Tablet Portrait', group: 'device', width: 1668, height: 2388, dpi: 150),
  CanvasPreset(id: 'tablet_l', label: 'Tablet Landscape', group: 'device', width: 2388, height: 1668, dpi: 150),
  CanvasPreset(id: 'desk_1080', label: 'Desktop Wallpaper (FHD)', group: 'device', width: 1920, height: 1080, dpi: 150),
  CanvasPreset(id: 'desk_2k', label: 'Desktop Wallpaper (2K)', group: 'device', width: 2560, height: 1440, dpi: 150),
  CanvasPreset(id: 'desk_4k', label: 'Desktop Wallpaper (4K)', group: 'device', width: 3840, height: 2160, dpi: 150),

  // Video & Web
  CanvasPreset(id: 'yt_thumb', label: 'YouTube Thumbnail', group: 'video', width: 1280, height: 720, dpi: 150),
  CanvasPreset(id: 'yt_banner', label: 'YouTube Channel Banner', group: 'video', width: 2560, height: 1440, dpi: 150),
  CanvasPreset(id: 'cinema_21_9', label: 'Ultrawide Cinema (21:9)', group: 'video', width: 2560, height: 1080, dpi: 150),
  CanvasPreset(id: 'slide_16_9', label: 'Presentation Slide (16:9)', group: 'video', width: 1920, height: 1080, dpi: 150),
  CanvasPreset(id: 'web_hero', label: 'Web Hero Banner', group: 'video', width: 1440, height: 900, dpi: 150),

  // For Printing (with DPI selector)
  CanvasPreset(id: 'manga', label: 'Manga Manuscript', group: 'print', width: 1476, height: 2085, dpi: 300, supportsDpi: true),
  CanvasPreset(id: 'comic_us', label: 'US Comic Page', group: 'print', width: 1988, height: 3075, dpi: 300, supportsDpi: true),
  CanvasPreset(id: 'postcard', label: 'Postcard (JP)', group: 'print', width: 1181, height: 1748, dpi: 300, supportsDpi: true),
  CanvasPreset(id: 'biz_card', label: 'Business Card', group: 'print', width: 1050, height: 600, dpi: 300, supportsDpi: true),
  CanvasPreset(id: 'a3', label: 'A3', group: 'print', width: 1754, height: 2480, dpi: 150, supportsDpi: true),
  CanvasPreset(id: 'a4', label: 'A4', group: 'print', width: 1240, height: 1754, dpi: 150, supportsDpi: true),
  CanvasPreset(id: 'a5', label: 'A5', group: 'print', width: 874, height: 1240, dpi: 150, supportsDpi: true),
  CanvasPreset(id: 'a6', label: 'A6', group: 'print', width: 620, height: 874, dpi: 150, supportsDpi: true),
  CanvasPreset(id: 'b4', label: 'B4', group: 'print', width: 1476, height: 2085, dpi: 150, supportsDpi: true),
  CanvasPreset(id: 'b5', label: 'B5', group: 'print', width: 1039, height: 1476, dpi: 150, supportsDpi: true),
  CanvasPreset(id: 'letter', label: 'US Letter (8.5×11")', group: 'print', width: 1275, height: 1650, dpi: 150, supportsDpi: true),
  CanvasPreset(id: 'legal', label: 'US Legal (8.5×14")', group: 'print', width: 1275, height: 2100, dpi: 150, supportsDpi: true),
  CanvasPreset(id: 'poster_24x36', label: 'Poster (2:3)', group: 'print', width: 1800, height: 2700, dpi: 150, supportsDpi: true),
];

const List<String> kBrushCategories = [
  'All',
  'Simple',
  'Sketch',
  'Comic',
  'Ink',
  'Airbrush',
  'Watercolor',
  'Paint',
  'Markers',
];

const List<BrushPreset> kDefaultBrushes = [
  BrushPreset(id: 'dip_hard', name: 'Dip Pen (Hard)', category: 'Ink', tab: 'Basic', size: 6, opacity: 1.0, hardness: 0.98, spacing: 0.08, taper: 0.25),
  BrushPreset(id: 'dip_soft', name: 'Dip Pen (Soft)', category: 'Ink', tab: 'Basic', size: 7, opacity: 1.0, hardness: 0.78, spacing: 0.1, taper: 0.3),
  BrushPreset(id: 'felt_hard', name: 'Felt Tip Pen (Hard)', category: 'Simple', tab: 'Basic', size: 10, opacity: 1.0, hardness: 0.95, spacing: 0.09, taper: 0.08),
  BrushPreset(id: 'felt_soft', name: 'Felt Tip Pen (Soft)', category: 'Simple', tab: 'Basic', size: 12, opacity: 0.92, hardness: 0.65, spacing: 0.1, taper: 0.1),
  BrushPreset(id: 'pen_fade', name: 'Pen (Fade)', category: 'Comic', tab: 'Basic', size: 8, opacity: 1.0, hardness: 0.92, spacing: 0.07, taper: 0.6),
  BrushPreset(id: 'gpen', name: 'G-Pen', category: 'Comic', tab: 'Featured', size: 7, opacity: 1.0, hardness: 0.97, spacing: 0.07, taper: 0.45),
  BrushPreset(id: 'mapping_pen', name: 'Mapping Pen', category: 'Comic', tab: 'Basic', size: 4, opacity: 1.0, hardness: 0.98, spacing: 0.06, taper: 0.5),
  BrushPreset(id: 'technical_pen', name: 'Technical Pen', category: 'Ink', tab: 'Basic', size: 3, opacity: 1.0, hardness: 1.0, spacing: 0.06, taper: 0.0),
  BrushPreset(id: 'ruling_pen', name: 'Ruling Pen', category: 'Ink', tab: 'Basic', size: 5, opacity: 1.0, hardness: 0.96, spacing: 0.06, taper: 0.05),
  BrushPreset(id: 'fountain_pen', name: 'Fountain Pen', category: 'Ink', tab: 'Featured', size: 6, opacity: 0.96, hardness: 0.95, spacing: 0.06, taper: 0.48),
  BrushPreset(id: 'brush_pen', name: 'Brush Pen', category: 'Ink', tab: 'Featured', size: 14, opacity: 1.0, hardness: 0.93, spacing: 0.06, taper: 0.65),
  BrushPreset(id: 'drawing_pen', name: 'Drawing Pen', category: 'Ink', tab: 'Basic', size: 5, opacity: 0.96, hardness: 0.9, spacing: 0.08, grain: 0.2),
  BrushPreset(id: 'ballpoint', name: 'Ballpoint Pen', category: 'Sketch', tab: 'Basic', size: 3, opacity: 0.85, hardness: 0.88, spacing: 0.09, grain: 0.25),
  BrushPreset(id: 'glass_pen', name: 'Glass Pen', category: 'Ink', tab: 'Featured', size: 4, opacity: 0.95, hardness: 0.94, spacing: 0.07, taper: 0.55),
  BrushPreset(id: 'pencil_graphite', name: 'Graphite Pencil', category: 'Sketch', tab: 'Featured', size: 6, opacity: 0.72, hardness: 0.55, spacing: 0.14, grain: 0.65),
  BrushPreset(id: 'pencil_hb', name: 'Pencil (HB)', category: 'Sketch', tab: 'Basic', size: 5, opacity: 0.68, hardness: 0.6, spacing: 0.14, grain: 0.55),
  BrushPreset(id: 'pencil_2b', name: 'Pencil (2B)', category: 'Sketch', tab: 'Basic', size: 8, opacity: 0.78, hardness: 0.48, spacing: 0.13, grain: 0.72, jitter: 0.14),
  BrushPreset(id: 'crayon_soft', name: 'Soft Crayon', category: 'Sketch', tab: 'Featured', size: 18, opacity: 0.84, hardness: 0.52, spacing: 0.15, grain: 0.9, jitter: 0.28),
  BrushPreset(id: 'conte_stick', name: 'Conte Stick', category: 'Sketch', tab: 'Basic', size: 22, opacity: 0.68, hardness: 0.4, spacing: 0.16, grain: 0.86, jitter: 0.22),
  BrushPreset(id: 'charcoal', name: 'Charcoal Stick', category: 'Sketch', tab: 'Featured', size: 20, opacity: 0.65, hardness: 0.35, spacing: 0.18, grain: 0.85, jitter: 0.2),
  BrushPreset(id: 'airbrush_soft', name: 'Airbrush (Normal)', category: 'Airbrush', tab: 'Basic', size: 48, opacity: 0.45, hardness: 0.08, spacing: 0.12, flow: 0.45),
  BrushPreset(id: 'airbrush_triangle', name: 'Airbrush (Soft)', category: 'Airbrush', tab: 'Featured', size: 64, opacity: 0.32, hardness: 0.04, spacing: 0.1, flow: 0.35),
  BrushPreset(id: 'soft_glow', name: 'Soft Glow', category: 'Airbrush', tab: 'Featured', size: 54, opacity: 0.42, hardness: 0.06, spacing: 0.08, flow: 0.55),
  BrushPreset(id: 'airbrush_spray', name: 'Spray Scatter', category: 'Airbrush', tab: 'Basic', size: 36, opacity: 0.5, hardness: 0.7, spacing: 0.22, scatter: 0.9, jitter: 0.5),
  BrushPreset(id: 'dust_speckle', name: 'Fine Mist Spray', category: 'Airbrush', tab: 'Basic', size: 42, opacity: 0.38, hardness: 0.6, spacing: 0.26, scatter: 1.0, jitter: 0.65, grain: 0.35),
  BrushPreset(id: 'wc_flat', name: 'Watercolor (Flat)', category: 'Watercolor', tab: 'Basic', size: 28, opacity: 0.52, hardness: 0.5, spacing: 0.1, flow: 0.6),
  BrushPreset(id: 'wc_wet', name: 'Watercolor (Wet)', category: 'Watercolor', tab: 'Featured', size: 34, opacity: 0.38, hardness: 0.22, spacing: 0.09, flow: 0.45, grain: 0.3),
  BrushPreset(id: 'wc_edge', name: 'Watercolor (Bleed)', category: 'Watercolor', tab: 'Basic', size: 30, opacity: 0.48, hardness: 0.35, spacing: 0.11, grain: 0.45),
  BrushPreset(id: 'gouache_wash', name: 'Gouache Wash', category: 'Watercolor', tab: 'Featured', size: 32, opacity: 0.78, hardness: 0.58, spacing: 0.1, flow: 0.7, grain: 0.42),
  BrushPreset(id: 'splatter_wash', name: 'Splatter Wash', category: 'Watercolor', tab: 'Basic', size: 30, opacity: 0.58, hardness: 0.62, spacing: 0.26, scatter: 0.95, jitter: 0.72, grain: 0.3),
  BrushPreset(id: 'impasto', name: 'Impasto Flat', category: 'Paint', tab: 'Featured', size: 26, opacity: 0.92, hardness: 0.78, spacing: 0.09, grain: 0.4),
  BrushPreset(id: 'oil_paint', name: 'Oil Paint', category: 'Paint', tab: 'Basic', size: 24, opacity: 0.88, hardness: 0.68, spacing: 0.1, grain: 0.55),
  BrushPreset(id: 'acrylic', name: 'Acrylic Bristle', category: 'Paint', tab: 'Basic', size: 22, opacity: 0.82, hardness: 0.6, spacing: 0.12, grain: 0.7, jitter: 0.15),
  BrushPreset(id: 'palette_knife', name: 'Palette Knife', category: 'Paint', tab: 'Featured', size: 30, opacity: 0.94, hardness: 0.88, spacing: 0.08, grain: 0.52, jitter: 0.18),
  BrushPreset(id: 'fan_bristle', name: 'Fan Bristle', category: 'Paint', tab: 'Basic', size: 34, opacity: 0.72, hardness: 0.64, spacing: 0.14, grain: 0.82, jitter: 0.32),
  BrushPreset(id: 'marker_chisel', name: 'Chisel Marker', category: 'Markers', tab: 'Basic', size: 22, opacity: 0.75, hardness: 0.88, spacing: 0.06, taper: 0.0),
  BrushPreset(id: 'highlighter', name: 'Highlighter', category: 'Markers', tab: 'Basic', size: 28, opacity: 0.38, hardness: 0.9, spacing: 0.05, taper: 0.0),
  BrushPreset(id: 'alcohol_marker', name: 'Alcohol Marker', category: 'Markers', tab: 'Featured', size: 18, opacity: 0.55, hardness: 0.72, spacing: 0.08),
  BrushPreset(id: 'fine_liner', name: 'Fine Liner', category: 'Markers', tab: 'Basic', size: 4, opacity: 0.95, hardness: 0.97, spacing: 0.05, taper: 0.05),
  BrushPreset(id: 'speedline_nib', name: 'Speedline Nib', category: 'Comic', tab: 'Featured', size: 5, opacity: 1.0, hardness: 0.99, spacing: 0.05, taper: 0.78),
  BrushPreset(id: 'stipple_pen', name: 'Stipple Pen', category: 'Comic', tab: 'Basic', size: 16, opacity: 0.9, hardness: 0.95, spacing: 0.38, scatter: 0.65, jitter: 0.45),
  BrushPreset(id: 'screentone', name: 'Screentone Dot', category: 'Comic', tab: 'Basic', size: 24, opacity: 0.75, hardness: 0.95, spacing: 0.45, grain: 0.5),
  BrushPreset(id: 'calligraphy', name: 'Calligraphy Nib', category: 'Ink', tab: 'Featured', size: 14, opacity: 1.0, hardness: 0.96, spacing: 0.06, taper: 0.35),
  BrushPreset(id: 'sparkle', name: 'Star Sparkle', category: 'Simple', tab: 'Featured', size: 20, opacity: 0.9, hardness: 0.9, spacing: 0.4, scatter: 0.8, jitter: 0.6, isSpecial: true),
  BrushPreset(id: 'ink_bristle', name: 'Ink Bristle', category: 'Paint', tab: 'Featured', size: 18, opacity: 0.92, hardness: 0.85, spacing: 0.14, grain: 0.55, jitter: 0.25),
  BrushPreset(id: 'chalk_pastel', name: 'Chalk Pastel', category: 'Sketch', tab: 'Featured', size: 26, opacity: 0.72, hardness: 0.4, spacing: 0.16, grain: 0.92, jitter: 0.35, scatter: 0.18),
  BrushPreset(id: 'dry_brush', name: 'Dry Brush', category: 'Paint', tab: 'Basic', size: 24, opacity: 0.78, hardness: 0.7, spacing: 0.15, grain: 0.78, jitter: 0.3),
  BrushPreset(id: 'confetti_spray', name: 'Confetti Spray', category: 'Airbrush', tab: 'Featured', size: 28, opacity: 0.85, hardness: 0.88, spacing: 0.28, scatter: 1.0, jitter: 0.75, grain: 0.1),
];

const List<int> kDefaultPalette = [
  0xFF111827, 0xFF374151, 0xFF6B7280, 0xFF9CA3AF, 0xFFE5E7EB, 0xFFFFFFFF,
  0xFFDC2626, 0xFFEA580C, 0xFFD97706, 0xFFFACC15, 0xFF65A30D, 0xFF16A34A,
  0xFF0D9488, 0xFF0891B2, 0xFF2563EB, 0xFF2554D9, 0xFF4F46E5, 0xFF7C3AED,
  0xFFC026D3, 0xFFDB2777, 0xFFFB7185, 0xFFFDBA74, 0xFF93C5FD, 0xFF86EFAC,
];

// 100% original procedural patterns generated locally — zero third-party license risk (CC0 / free for commercial art).
const List<MaterialPattern> kMaterialPatterns = [
  MaterialPattern(id: 'jp_wave_col', name: 'Seigaiha Wave', category: 'Japanese Texture (Color)', colorA: 0xFF1E3A8A, colorB: 0xFFDBEAFE, kind: 'wave'),
  MaterialPattern(id: 'jp_wave_gray', name: 'Seigaiha Gray', category: 'Japanese Texture (Gray)', colorA: 0xFF475569, colorB: 0xFFF1F5F9, kind: 'wave', isGray: true),
  MaterialPattern(id: 'jp_sakura_col', name: 'Sakura Petals', category: 'Japanese Texture (Color)', colorA: 0xFFEC4899, colorB: 0xFFFDF2F8, kind: 'sakura'),
  MaterialPattern(id: 'jp_scales_col', name: 'Dragon Scales', category: 'Japanese Texture (Color)', colorA: 0xFF065F46, colorB: 0xFFD1FAE5, kind: 'scales'),
  MaterialPattern(id: 'jp_cloud_col', name: 'Soft Mist', category: 'Japanese Texture (Color)', colorA: 0xFF0369A1, colorB: 0xFFE0F2FE, kind: 'clouds'),
  MaterialPattern(id: 'cloth_col', name: 'Linen Weave', category: 'Cloth Patterns (Color)', colorA: 0xFF92400E, colorB: 0xFFFEF3C7, kind: 'weave'),
  MaterialPattern(id: 'cloth_gray', name: 'Canvas Weave', category: 'Cloth Patterns (Gray)', colorA: 0xFF64748B, colorB: 0xFFE2E8F0, kind: 'weave', isGray: true),
  MaterialPattern(id: 'cloth_plaid_red', name: 'Tartan Plaid', category: 'Cloth Patterns (Color)', colorA: 0xFF991B1B, colorB: 0xFFFEE2E2, kind: 'plaid'),
  MaterialPattern(id: 'cloth_plaid_navy', name: 'Denim Plaid', category: 'Cloth Patterns (Color)', colorA: 0xFF1E40AF, colorB: 0xFFDBEAFE, kind: 'plaid'),
  MaterialPattern(id: 'cloth_chevron', name: 'Zigzag Knit', category: 'Cloth Patterns (Color)', colorA: 0xFF7C3AED, colorB: 0xFFF5F3FF, kind: 'chevron'),
  MaterialPattern(id: 'pat_dot_col', name: 'Polka Studio', category: 'Patterns (Color)', colorA: 0xFF2554D9, colorB: 0xFFEFF6FF, kind: 'dots'),
  MaterialPattern(id: 'pat_dot_gray', name: 'Halftone 20%', category: 'Patterns (Gray)', colorA: 0xFF1E293B, colorB: 0xFFFFFFFF, kind: 'dots', isGray: true),
  MaterialPattern(id: 'pat_stripe_col', name: 'Diagonal Stripe', category: 'Patterns (Color)', colorA: 0xFF0F766E, colorB: 0xFFCCFBF1, kind: 'stripes'),
  MaterialPattern(id: 'pat_checker_bw', name: 'Classic Checker', category: 'Patterns (Gray)', colorA: 0xFF111827, colorB: 0xFFF8FAFC, kind: 'checker', isGray: true),
  MaterialPattern(id: 'pat_checker_col', name: 'Mint Checker', category: 'Patterns (Color)', colorA: 0xFF0D9488, colorB: 0xFFECFEFF, kind: 'checker'),
  MaterialPattern(id: 'pat_stars_night', name: 'Starry Night', category: 'Patterns (Color)', colorA: 0xFFFACC15, colorB: 0xFF0F172A, kind: 'stars'),
  MaterialPattern(id: 'pat_confetti', name: 'Confetti Party', category: 'Patterns (Color)', colorA: 0xFFF43F5E, colorB: 0xFFFFFBEB, kind: 'confetti'),
  MaterialPattern(id: 'pat_wave_soft', name: 'Ocean Ripples', category: 'Patterns (Color)', colorA: 0xFF0284C7, colorB: 0xFFE0F2FE, kind: 'waves_soft'),
  MaterialPattern(id: 'geo_hex_col', name: 'Hex Mesh', category: 'Geometry Patterns (Color)', colorA: 0xFF4338CA, colorB: 0xFFEEF2FF, kind: 'hex'),
  MaterialPattern(id: 'geo_honey', name: 'Honeycomb', category: 'Geometry Patterns (Color)', colorA: 0xFFD97706, colorB: 0xFFFEF3C7, kind: 'honeycomb'),
  MaterialPattern(id: 'geo_dia_gray', name: 'Diamond Tone', category: 'Geometry Patterns (Gray)', colorA: 0xFF334155, colorB: 0xFFF8FAFC, kind: 'diamond', isGray: true),
  MaterialPattern(id: 'geo_crosshatch', name: 'Ink Crosshatch', category: 'Geometry Patterns (Gray)', colorA: 0xFF1E293B, colorB: 0xFFFFFFFF, kind: 'crosshatch', isGray: true),
  MaterialPattern(id: 'geo_chevron_g', name: 'Chevron Mono', category: 'Geometry Patterns (Gray)', colorA: 0xFF475569, colorB: 0xFFF1F5F9, kind: 'chevron', isGray: true),
  MaterialPattern(id: 'geo_mesh', name: 'Wire Mesh', category: 'Geometry Patterns (Gray)', colorA: 0xFF64748B, colorB: 0xFFF8FAFC, kind: 'mesh', isGray: true),
  MaterialPattern(id: 'mat_stone_gray', name: 'Paper Grain', category: 'Material Patterns (Gray)', colorA: 0xFF78716C, colorB: 0xFFFAFAF9, kind: 'stone', isGray: true),
  MaterialPattern(id: 'mat_brick_col', name: 'Terracotta Brick', category: 'Material Patterns (Color)', colorA: 0xFFB45309, colorB: 0xFFFEF3C7, kind: 'bricks'),
  MaterialPattern(id: 'mat_wood_col', name: 'Warm Wood Grain', category: 'Material Patterns (Color)', colorA: 0xFF78350F, colorB: 0xFFFDE68A, kind: 'wood'),
  MaterialPattern(id: 'mat_terrazzo', name: 'Studio Terrazzo', category: 'Material Patterns (Color)', colorA: 0xFF334155, colorB: 0xFFF5F5F4, kind: 'terrazzo'),
  MaterialPattern(id: 'mat_lattice_col', name: 'Shoji Lattice', category: 'Material Patterns (Color)', colorA: 0xFF7C2D12, colorB: 0xFFFFFBEB, kind: 'lattice'),
];
