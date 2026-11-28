import 'dart:convert';
import 'dart:typed_data';

/// A product display standard from the portal (GET /api/v1/display-standards): what the shelf
/// should look like for a channel -- reference photo, instructions and checklist.
class DisplayStandard {
  DisplayStandard({
    required this.id,
    required this.name,
    this.channel,
    this.channelDesc,
    this.instructions,
    this.checklist = const [],
    this.referencePhoto,
  });

  final int id;
  final String name;

  /// sfa_customers.channel; null = every channel without its own standard.
  final String? channel;
  final String? channelDesc;
  final String? instructions;
  final List<String> checklist;

  /// Data URL of the reference photo (null: none).
  final String? referencePhoto;

  Uint8List? _bytes;

  Uint8List? get referenceBytes {
    final p = referencePhoto;
    if (p == null || p.isEmpty) return null;
    try {
      return _bytes ??= base64Decode(p.substring(p.indexOf(',') + 1));
    } catch (_) {
      return null;
    }
  }

  factory DisplayStandard.fromJson(Map<String, dynamic> j) => DisplayStandard(
        id: (j['id'] is num) ? (j['id'] as num).toInt() : int.tryParse('${j['id']}') ?? 0,
        name: (j['name'] ?? '').toString(),
        channel: (j['channel'] ?? '').toString().isEmpty ? null : j['channel'].toString(),
        channelDesc: j['channel_desc']?.toString(),
        instructions: j['instructions']?.toString(),
        checklist: (j['checklist'] is List) ? (j['checklist'] as List).map((e) => e.toString()).toList() : const [],
        referencePhoto: j['reference_photo']?.toString(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'channel': channel,
        'channel_desc': channelDesc,
        'instructions': instructions,
        'checklist': checklist,
        'reference_photo': referencePhoto,
      };
}

/// The standard for this outlet: its channel's, else the all-channels one, else none.
DisplayStandard? displayStandardFor(List<DisplayStandard> standards, Map<String, dynamic> routeCall) {
  final channel = (routeCall['channel'] ?? '').toString().trim();
  final desc = (routeCall['channel_desc'] ?? '').toString().trim().toLowerCase();
  DisplayStandard? general;
  for (final s in standards) {
    if (s.channel != null && channel.isNotEmpty && s.channel == channel) return s;
    // Older downloads carry only channel_desc.
    if (s.channel != null && channel.isEmpty && desc.isNotEmpty && (s.channelDesc ?? '').trim().toLowerCase() == desc) {
      return s;
    }
    if (s.channel == null) general ??= s;
  }
  return general;
}
