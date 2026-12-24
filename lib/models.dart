/// Model catalog and option lists for the Cloudinary Image Generation API.
class AiModels {
  /// Valid `model.id` values for POST /text_to_image.
  static const List<String> textToImage = [
    'nano-banana-1',
    'nano-banana-2-lite',
    'nano-banana-2',
    'flux-2-klein-9b',
    'flux-2-flash',
    'flux-2-pro',
    'recraft-v3',
    'recraft-v4',
    'recraft-v4.1-utility',
    'recraft-v4.1-utility-pro',
    'gpt-image-1-mini',
    'gpt-image-2',
    'gpt-image-2.5-flare',
    'gpt-image-2.5-sunburst',
    'ideogram-v4-base',
    'ideogram-v4-turbo',
    'muse-image',
    'mai-image-2.5',
    'seedream-5-lite',
    'seedream-5-pro',
    'grok-imagine-image',
    'grok-imagine-image-2.0-low',
    'qwen-image-3',
  ];

  /// Base ids that have a `-edit` counterpart usable on POST /image_to_image.
  static const Set<String> _editCapable = {
    'nano-banana-1',
    'nano-banana-2-lite',
    'nano-banana-2',
    'flux-2-klein-9b',
    'flux-2-flash',
    'flux-2-pro',
    'recraft-v3',
    'gpt-image-1-mini',
    'gpt-image-2',
    'gpt-image-2.5-flare',
    'gpt-image-2.5-sunburst',
    'muse-image',
    'mai-image-2.5',
    'seedream-5-lite',
    'seedream-5-pro',
    'grok-imagine-image',
    'grok-imagine-image-2.0-low',
    'qwen-image-3',
  };

  /// Returns the `-edit` model id for image_to_image, or null when the model
  /// has no edit counterpart (use auto mode instead).
  static String? editIdFor(String baseId) =>
      _editCapable.contains(baseId) ? '$baseId-edit' : null;

  /// `-edit` model ids offered in the image-to-image picker.
  static List<String> get imageToImage =>
      textToImage.where(_editCapable.contains).map((m) => '$m-edit').toList();
}

/// Supported aspect ratios (Cloudinary DeclarativeImageSize).
class AspectRatios {
  static const List<String> all = ['1:1', '16:9', '9:16', '4:3', '3:4'];

  /// Width/height factors used to draw the ratio preview chips.
  static List<double> factors(String ratio) {
    switch (ratio) {
      case '16:9':
        return [16, 9];
      case '9:16':
        return [9, 16];
      case '4:3':
        return [4, 3];
      case '3:4':
        return [3, 4];
      default:
        return [1, 1];
    }
  }
}

/// Supported resolutions (longest edge: 0.5K~512, 1K~1024, 2K~2048, 4K~4096).
class Resolutions {
  static const List<String> all = ['0.5K', '1K', '2K', '4K'];
}

/// Supported output formats.
class OutputFormats {
  static const List<String> all = ['png', 'jpeg', 'webp'];
}

/// Batch set types mirroring the Drawstock wallpaper pipeline.
enum SetType { single, h24, dual, battery, mix }

class SetVariant {
  final String label;
  final String suffix;
  const SetVariant(this.label, this.suffix);
}

/// A story arc: how a set's subject progresses across its variants.
/// Stages are prompt fragments, one per variant (4 for 24h, 6 for battery).
class SetArc {
  final String id;
  final String label;
  final String hint;
  final List<String> stages;
  const SetArc(this.id, this.label, this.hint, this.stages);
}

class SetArcs {
  static const List<SetArc> h24 = [
    SetArc(
      'light',
      'Light only',
      'Only the lighting and atmosphere change.',
      [
        ', 6 am crisp sunrise dawn: pale pastel pink-and-gold morning sky and backdrop, low soft rose-gold sunbeams slanting from the left, cool dewy morning mist in the air, delicate long cool-blue shadows, airy fresh tranquil awakening mood',
        ', 1 pm bright midday: vivid clear sunlit sky and backdrop, high overhead pure white-gold daylight, rich saturated true colors, crisp short shadows directly beneath, sparkling crystal-clear detail, zero mist, bright energetic clarity',
        ', 6:30 pm dramatic fiery sunset dusk: rich burnt-orange, deep crimson and twilight-violet sky and backdrop, blazing low amber-gold sunset rays raking from the right, long theatrical deep shadows, intense golden rim light tracing every edge, warm glowing ambient lights and golden bokeh starting to shimmer as dusk settles',
        ', 11:30 pm cinematic deep midnight: pitch-dark velvety indigo night sky and starry dark backdrop with zero daytime brightness, 75 percent of the frame in rich deep nocturnal shadow, crisp silver-blue moonlight rim-lighting the subject silhouette, vivid warm glowing practical lights, fairy lights or soft nocturnal sparkles shining brightly against the dark night for dramatic contrast, never a flat blue tint',
      ],
    ),
    SetArc(
      'bloom',
      'Bloom cycle',
      'The subject blooms and rests through the day.',
      [
        ', 6 am crisp sunrise dawn: the subject newly awakening with delicate buds beginning to open, pale pink-and-gold morning sky, soft rose-gold low sunlight, cool dewy mist and fresh morning stillness',
        ', 1 pm bright midday sun: the subject in full vibrant bloom at its peak, clear sunlit backdrop, pure overhead white-gold daylight, rich vivid colors, crisp shadows and sparkling micro-detail',
        ', 6:30 pm dramatic fiery sunset dusk: the subject mature and lush, deep burnt-orange, crimson and violet twilight sky and backdrop, blazing low amber sunset rays, dramatic long shadows, glowing golden rim light and warm dusk sparkles',
        ', 11:30 pm cinematic deep midnight: the subject gently closed at rest under a pitch-dark velvety starry indigo night sky, zero daytime brightness, 75 percent deep nocturnal shadow, crisp silver-blue moonlight rim highlights and soft magical warm firefly or fairy-light glow against the dark night',
      ],
    ),
    SetArc(
      'rhythm',
      'Daily rhythm',
      'The scene goes quiet, busy, then quiet again.',
      [
        ', 6 am quiet sunrise dawn: the scene calm and peaceful in pale pastel pink-and-gold morning light, soft low sunbeams from the left, cool morning mist and long gentle shadows',
        ', 1 pm bright bustling midday: the scene vibrant and alive under clear overhead sunlit daylight, vivid true colors, crisp short shadows and sparkling high-clarity detail',
        ', 6:30 pm dramatic fiery sunset evening: deep burnt-orange, crimson and purple-violet dusk sky and backdrop, long theatrical shadows, blazing amber rim light, warm streetlamps, lanterns or ambient lights glowing as twilight settles',
        ', 11:30 pm silent deep midnight: the scene hushed and asleep under a pitch-dark starry midnight-indigo sky, zero daytime brightness, 75 percent deep nocturnal shadow, crisp silver moonlight edges and vivid warm glowing night lights shining against the darkness',
      ],
    ),
  ];

  static const List<SetArc> battery = [
    SetArc(
      'energy',
      'Energy glow',
      'Pure glow progression, identical scene and identical hue.',
      [
        ', power level 0 of 100 (dormant): ultra-dark near-black nocturnal silhouette with about 90 percent of the frame in deep obsidian shadow, subject barely outlined in darkness, only one tiny faint dying spark of its own glow hue at the core, zero bloom, zero light spill',
        ', power level 20 of 100 (low spark): deep dark scene with about 75 percent shadow, a small dim glowing core awakening in the exact same hue with a tight modest halo, subtle faint light spill touching only the nearest edges of the subject, outer background pitch dark',
        ', power level 40 of 100 (building): moody half-lit scene with about 55 percent shadow, the identical hue clearly brighter and steadier, luminous halo reaching a quarter of the frame width, visible energy rays and reflections lighting the front of the subject while outer edges stay dark',
        ', power level 60 of 100 (strong): vividly energized scene two stops brighter with about 35 percent shadow, the same hue burning hot with a rich radiant aura and wide bloom across half the frame, clear light beams and glowing sparks across the mid-ground, only outer corners dark',
        ', power level 80 of 100 (high power): intensely radiant scene with about 15 percent shadow, the unchanged hue near-white hot at the core with vivid saturated aura, dramatic volumetric light beams, glowing energy particles, bright haze and crisp lens flare bathing almost the whole scene',
        ', power level 100 of 100 (full peak): explosive maximum-output radiance flooding the entire frame in the exact same hue, blazing white-hot energy core with intense saturated rim, epic volumetric rays, star-burst lens flare, sparkling energy particles and luminous atmospheric haze everywhere, zero dark areas while keeping the main subject sharp and clearly recognizable',
      ],
    ),
    SetArc(
      'growth',
      'Growth',
      'The subject grows from tiny to monumental, same glow hue throughout.',
      [
        ', power level 0 of 100 (dormant): a tiny dormant seed of the subject occupying about a tenth of the frame height in 90 percent deep obsidian darkness, lit only by one tiny faint dying spark of its own glow hue, zero bloom',
        ', power level 20 of 100 (low spark): the subject sprouting to about a quarter of the frame height in 75 percent deep shadow, a small dim core of the exact same hue with a tight halo and faint spill on the nearest surface',
        ', power level 40 of 100 (building): the subject growing to about half the frame height in 55 percent shadow, the identical hue clearly brighter with a halo a quarter of the frame wide, visible energy rays and reflections appearing',
        ', power level 60 of 100 (strong): the subject filling about two thirds of the frame and two stops brighter, the same hue burning hot with wide radiant bloom and glowing sparks across half the frame, only corners dark',
        ', power level 80 of 100 (high power): the subject near-monumental filling most of the frame with about 85 percent lit, the unchanged hue near-white hot at the core with dramatic volumetric beams, lens flare and bright glowing haze',
        ', power level 100 of 100 (full peak): the subject monumental and dominating the frame at explosive peak power, the entire image flooded in the exact same hue, blazing white-hot core, epic volumetric rays, star-burst flare and sparkling energy particles everywhere, zero dark areas with crisp recognizable subject detail',
      ],
    ),
    SetArc(
      'awaken',
      'Awakening',
      'The subject wakes from stillness to full dynamism, same glow hue throughout.',
      [
        ', power level 0 of 100 (dormant): the subject dormant and perfectly still in 90 percent deep obsidian shadow, silhouette barely visible, lit only by one tiny faint dying ember of its own glow hue, zero bloom',
        ', power level 20 of 100 (low spark): the first subtle stir in 75 percent deep shadow, one thin glowing crack of the exact same hue with a tight halo breaking the darkness, faint spill on the nearest contour',
        ', power level 40 of 100 (building): the subject stirring awake with gentle motion in 55 percent shadow, the identical hue spreading brighter with a halo a quarter of the frame wide, energy rays and reflections across mid distance',
        ', power level 60 of 100 (strong): the subject active and dynamic two stops brighter, the same hue burning hot with wide radiant bloom, glowing energy trails and sparks across half the frame, only corners dark',
        ', power level 80 of 100 (high power): the subject intensely alive with about 85 percent of the frame lit, the unchanged hue near-white hot, heavy bloom, dramatic volumetric beams, lens flare and energy streaming off its form',
        ', power level 100 of 100 (full peak): the subject at explosive peak vitality flooding the entire frame in the exact same hue, blazing white-hot core, epic star-burst flare, swirling glowing particles and luminous haze everywhere, zero dark areas with sharp recognizable subject detail',
      ],
    ),
  ];

  static bool _hasAny(String p, List<String> words) =>
      words.any(p.contains);

  /// Smart pick for 24h arcs from prompt keywords (local, no API call).
  static String suggestH24(String prompt) {
    final p = prompt.toLowerCase();
    if (_hasAny(p, [
      'flower', 'lotus', 'bloom', 'blossom', 'plant', 'tree', 'leaf',
      'leaves', 'garden', 'petal', 'rose', 'nature', 'forest', 'flora'
    ])) {
      return 'bloom';
    }
    if (_hasAny(p, [
      'city', 'street', 'urban', 'people', 'crowd', 'market', 'traffic',
      'cafe', 'town', 'village', 'lifestyle'
    ])) {
      return 'rhythm';
    }
    return 'light';
  }

  /// Smart pick for battery arcs from prompt keywords (local, no API call).
  static String suggestBattery(String prompt) {
    final p = prompt.toLowerCase();
    if (_hasAny(p, [
      'flower', 'plant', 'tree', 'seed', 'leaf', 'garden', 'crystal',
      'bloom', 'nature', 'lotus'
    ])) {
      return 'growth';
    }
    if (_hasAny(p, [
      'creature', 'dragon', 'animal', 'being', 'spirit', 'robot',
      'phoenix', 'bird', 'beast'
    ])) {
      return 'awaken';
    }
    return 'energy';
  }
}

class SetTypes {
  /// Shared negative guard: wallpapers must never contain rendered text,
  /// numbers, symbols, icons or watermarks. Battery stages are described
  /// purely as light energy - never with percents or the word "battery" -
  /// because mentioning them makes models draw "20%" text or battery icons.
  static const noTextGuard =
      ', no text, no letters, no numbers, no symbols, no icons, no watermark';

  static String label(SetType t) => switch (t) {
        SetType.single => 'Single',
        SetType.h24 => '24-Hour',
        SetType.dual => 'Dual',
        SetType.battery => 'Battery',
        SetType.mix => 'Mix',
      };

  static String description(SetType t) => switch (t) {
        SetType.single =>
          'Portrait wallpaper plus its foldable/tablet landscape companion (7:6, 2800x2400 JPEG), the same artwork extended sideways.',
        SetType.h24 =>
          '4 images per prompt. A neutral anchor image is generated first '
          '(used only as the chaining reference, not part of the set); '
          'Morning, Afternoon, Evening and Night are chained from it via '
          'image-to-image, keeping the identical subject and background. '
          'Never any text or watermarks. Story arc auto-picks per prompt '
          '(light, bloom, rhythm) or set it manually.',
        SetType.dual =>
          '2 images per prompt. A neutral anchor image is generated first '
          '(reference only, not part of the set); Lock (tight close-up) and '
          'Home (pulled-back wide view) are chained from it.',
        SetType.battery =>
          '6 images per prompt as a pure light-energy progression. A neutral '
          'anchor image is generated first (reference only, not part of the '
          'set); the 0%-100% stages are chained from it - identical scene, '
          'growing glow, never any text, numbers, percent signs or battery icons. '
          'Story arc auto-picks per prompt (energy, growth, awakening) or set it manually.',
        SetType.mix =>
          'Split your prompts across 24-Hour, Battery, Dual and Single sets. '
          'Set the counts yourself or auto-distribute. Every multi-image set '
          'chains its variants from its own hidden anchor image for consistency.',
      };

  static const Map<SetType, List<SetVariant>> variants = {
    SetType.single: [
      // The portrait master: also the chaining anchor for its companion.
      SetVariant('Wallpaper', ''),
      // Foldable/tablet companion (store rule: JPEG, >= 2800x2400, 7:6,
      // max 25 MP / 8 MB). NEVER a new scene: the portrait artwork is
      // extended sideways into a wider frame via image edit - same subject,
      // palette and mood, background continued to the left and right.
      SetVariant(
          'Landscape',
          ', extend this portrait wallpaper outward into a wider landscape frame for foldable and tablet screens (7:6, slightly wider than tall)'
          ', this is the very same artwork continued sideways, not a new picture'
          ', keep the exact same subject identity, geometry, pose, scale, materials, color palette, lighting direction, rendering style and mood'
          ' - it must be recognizably the same wallpaper at thumbnail size'
          ', keep the original portrait composition intact in the middle and continue the existing background, environment and atmosphere naturally to the left and right with seamless matching detail, perspective and light'
          ', hero centered horizontally, hero mass slightly below center, whole hero inside the frame with at least 12 percent safe margin on the left and right edges and 6 percent on the top and bottom'
          ', quiet low-detail upper third for the clock and widgets'
          ', do not crop the subject, do not stretch or squash, do not zoom in, do not duplicate or mirror the subject, do not add new structures or elements the reference does not contain, no borders, no letterbox bars, no blurred side fills$noTextGuard'),
    ],
    SetType.h24: [
      SetVariant('Morning',
          ', 6 am dawn: key light low on the horizon from the left at about 10 degrees elevation, roughly 3000K rose-gold color temperature, long soft shadows stretching to the right, low-lying mist, cool blue shadow tones, high-key gentle contrast, fresh tranquil mood$noTextGuard'),
      SetVariant('Afternoon',
          ', 1 pm midday: key light almost straight overhead at about 80 degrees elevation, roughly 5600K neutral white daylight, short hard shadows directly under the subject, no mist, maximum color saturation and micro-detail, bright high-contrast clarity$noTextGuard'),
      SetVariant('Evening',
          ', 6 pm golden hour: key light raking in low from the right at about 8 degrees elevation, roughly 2200K amber-orange color temperature, long dramatic shadows falling to the left, warm haze and strong rim light tracing every edge, glowing low-sun flare$noTextGuard'),
      SetVariant('Night',
          ', 11 pm night: no sun, only cool moonlight from high behind at roughly 7500K deep indigo, about 70 percent of the frame in deep shadow, silver specular highlights on edges only, soft local glow from the scene own light sources, low-key nocturnal calm$noTextGuard'),
    ],
    SetType.dual: [
      SetVariant('Lock',
          ', lock screen framing: macro close-up, the hero fills about 80 percent of the frame height, shallow depth of field with a softly blurred background, striking fine surface detail, hero mass in the lower two thirds$noTextGuard'),
      SetVariant('Home',
          ', home screen framing: wide establishing view of the same scene pulled far back, the hero now occupies only about 30 percent of the frame height and sits low, deep focus, generous calm negative space and quiet low-detail area across the upper half for icons and widgets$noTextGuard'),
    ],
    SetType.battery: [
      // Measurable luminance ladder. Each stage states an ABSOLUTE target
      // (lit area, brightness, bloom radius, shadow depth) instead of a
      // vague adjective, because "bright" vs "brilliant" vs "maximum"
      // makes image models produce near-identical frames at the top end.
      SetVariant('0%',
          ', charge level 0 of 100: the scene is almost completely dark, about 5 percent of the frame carries any light, a single dim ember of its own glow hue no larger than a coin, no bloom, no light spill, deep crushed black shadows filling the rest of the frame$noTextGuard'),
      SetVariant('20%',
          ', charge level 20 of 100: about 20 percent of the frame is lit, the glow is a thin low-intensity core with a tight halo roughly twice its own size, faint light spill on the nearest surface only, the outer two thirds of the frame still sit in deep shadow$noTextGuard'),
      SetVariant('40%',
          ', charge level 40 of 100: about 40 percent of the frame is lit, the glow core is clearly brighter and its halo now reaches roughly a quarter of the frame width, visible light rays and reflections on mid-distance surfaces, shadows softened to dark grey but the frame edges stay dark$noTextGuard'),
      SetVariant('60%',
          ', charge level 60 of 100: about 60 percent of the frame is lit and roughly two stops brighter than the previous stage, the glow core is burning hot with a wide bloom reaching half the frame width, strong rays and reflections across the whole mid-ground, only the frame corners remain dark$noTextGuard'),
      SetVariant('80%',
          ', charge level 80 of 100: about 80 percent of the frame is lit and clearly brighter again, the glow core is near-white hot at its center, heavy bloom with visible lens flare and volumetric light beams crossing the frame, bright haze filling the air, barely any shadow left except thin contact shadows$noTextGuard'),
      SetVariant('100%',
          ', charge level 100 of 100: the whole frame is flooded with light at maximum output, the glow core is blown out pure white at its center with saturated hue at its rim, extreme bloom covering the entire frame, strong star-burst flare, glowing atmospheric haze everywhere, zero dark areas anywhere in the image$noTextGuard'),
    ],
    // Mix has no fixed variants: each prompt is assigned one of the
    // concrete set types at generation time.
    SetType.mix: [],
  };
}
