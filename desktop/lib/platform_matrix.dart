class StockPlatform {
  final String id;
  final String name;
  const StockPlatform(this.id, this.name);
}

class StockContentType {
  final String id;
  final String label;
  final List<String> extensions;
  final Set<String> supportedPlatforms;
  const StockContentType(this.id, this.label, this.extensions, this.supportedPlatforms);
}

const kPlatforms = [
  StockPlatform('adobe', 'Adobe Stock'),
  StockPlatform('shutterstock', 'Shutterstock'),
  StockPlatform('pond5', 'Pond5'),
  StockPlatform('freepik', 'Freepik'),
  StockPlatform('vecteezy', 'Vecteezy'),
];

const kContentTypes = [
  StockContentType('PHOTO', 'Photo / Image', ['jpg', 'jpeg', 'png', 'webp', 'tif', 'tiff'], {'adobe', 'shutterstock', 'pond5', 'freepik', 'vecteezy'}),
  StockContentType('VECTOR', 'Vector (EPS/SVG/AI)', ['eps', 'svg', 'ai'], {'adobe', 'shutterstock', 'pond5', 'freepik', 'vecteezy'}),
  StockContentType('PSD', 'PSD Template', ['psd'], {'pond5', 'freepik', 'vecteezy'}),
  StockContentType('VIDEO', 'Stock Video / 4K', ['mp4', 'mov', 'avi', 'webm'], {'adobe', 'shutterstock', 'pond5', 'freepik', 'vecteezy'}),
  StockContentType('MOTION', 'Motion & Loops', ['mp4', 'mov', 'aep'], {'adobe', 'shutterstock', 'pond5', 'freepik', 'vecteezy'}),
  StockContentType('AUDIO', 'Audio & SFX', ['wav', 'mp3', 'aiff', 'flac'], {'pond5'}),
];

const kAiBlockedPlatforms = {'shutterstock', 'pond5'};

Set<String> allowedPlatformsFor(String contentTypeId, bool isAi) {
  final ct = kContentTypes.firstWhere((c) => c.id == contentTypeId, orElse: () => kContentTypes.first);
  final out = Set<String>.from(ct.supportedPlatforms);
  if (isAi) out.removeAll(kAiBlockedPlatforms);
  out.remove('vecteezy'); // Paused until upload HAR is provided
  return out;
}

String detectContentType(String fileName) {
  final ext = fileName.contains('.') ? fileName.split('.').last.toLowerCase() : '';
  for (final ct in kContentTypes) {
    if (ct.extensions.contains(ext)) return ct.id;
  }
  return 'VIDEO';
}
