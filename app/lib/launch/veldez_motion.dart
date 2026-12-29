// Veldez Mobile's default launch animation (Mist Glass): a V of two frosted
// glass arms assembles above a deep-sea-slate page, a dusk-purple diamond pops
// in over the point, and "VELDEZ" + "mobile" rise into place.
//
//   0.00–1.15  aperture ring ripples out; a soft bloom opens
//   0.08–0.78  the purple diamond pops in above the V
//   0.20–1.20  the left, then right, V arm glide in and settle
//   0.90–1.65  a specular sheen crosses the glass
//   1.06–1.88  "VELDEZ" rises through its mask
//   1.26–2.08  "mobile" follows
//   2.25–3.05  a second sheen crosses the arms
//   3.15–3.78  the whole layer dissolves as the app takes over
//   3.80       end; the overlay fades back to the app
import 'dart:ui' show Color;

abstract final class VeldezMotion {
  static const total = Duration(milliseconds: 3800);

  /// Logo coordinates are the 1080×1920 stage of the original Mist Glass
  /// design; the painter scales them around the launcher icon square.
  static const stageHeight = 1920.0;

  /// The V logo's centre on the 1080×1920 stage.
  static const logoY = 873.6;

  /// Stage pixels per launcher-icon width (the icon is 443 stage px).
  static const iconStage = 443.0;

  static const wordmark = 'VELDEZ';
  static const subtitle = 'mobile';
  static const wordmarkSize = 84.0;
  static const subtitleSize = 34.0;

  static const mist = Color(0xFF9AA8C7);
  static const dusk = Color(0xFFBEAEDE);
  static const mistLight = Color(0xFFE8EBF2);
  static const slateTop = Color(0xFF1D222C);
  static const slateBottom = Color(0xFF13161D);
}
