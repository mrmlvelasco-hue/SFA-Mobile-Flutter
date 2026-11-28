import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_colors.dart';
import '../../core/app_theme.dart';
import '../../core/photo_service.dart';
import '../../core/ui.dart';
import '../master_data/master_data_state.dart';
import 'call_navigation.dart';
import 'call_state.dart';
import 'display_standard.dart';

/// Product display (DISPLAY_CHECK_ENABLED): the outlet's display standard (reference photo,
/// instructions, checklist from the portal), the agent's shelf photos (camera only, between
/// DISPLAY_CHECK_MIN_PHOTOS and _MAX_PHOTOS), the ticked checklist and remarks. Sent to
/// route/display-check; supervisors review it in the portal. Pops with true once sent.
class DisplayCheckScreen extends StatefulWidget {
  const DisplayCheckScreen({super.key, required this.ctx});
  final CallContext ctx;

  @override
  State<DisplayCheckScreen> createState() => _DisplayCheckScreenState();
}

class _DisplayCheckScreenState extends State<DisplayCheckScreen> {
  final List<CapturedPhoto> _photos = [];
  final Map<String, bool> _answers = {};
  final _remarks = TextEditingController();
  bool _opening = false;
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _remarks.dispose();
    super.dispose();
  }

  Future<void> _take() async {
    final params = context.read<MasterDataState>().parameters;
    if (_photos.length >= params.displayCheckMaxPhotos) return;
    setState(() {
      _opening = true;
      _error = null;
    });
    try {
      final photo = await PhotoService.instance
          .takePhoto(maxSizePx: params.startCallPhotoMaxSizePx, quality: params.startCallPhotoQuality);
      if (photo != null && mounted) setState(() => _photos.add(photo));
    } catch (e) {
      if (mounted) setState(() => _error = 'The camera could not be opened ($e). Check the camera permission.');
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  Future<void> _send(DisplayStandard? standard) async {
    final params = context.read<MasterDataState>().parameters;
    if (_photos.length < params.displayCheckMinPhotos) {
      await messageDialog(context, 'Product display',
          'Take at least ${params.displayCheckMinPhotos} photo${params.displayCheckMinPhotos == 1 ? '' : 's'} of the display.');
      return;
    }
    final unticked = (standard?.checklist ?? const <String>[]).where((c) => _answers[c] != true).length;
    if (unticked > 0 && _remarks.text.trim().isEmpty) {
      await messageDialog(context, 'Product display',
          '$unticked checklist item${unticked == 1 ? ' is' : 's are'} not met. Add a remark saying why.');
      return;
    }
    if (!mounted) return;
    setState(() => _sending = true);
    final fix = await endOfCallFix(context);
    if (!mounted) return;
    final result = await context.read<CallState>().submitDisplayCheck(
          routeCall: widget.ctx.raw,
          photos: _photos,
          answers: {for (final c in standard?.checklist ?? const <String>[]) c: _answers[c] == true},
          standardId: standard?.id,
          standardName: standard?.name,
          remarks: _remarks.text.trim(),
          fix: fix,
        );
    if (!mounted) return;
    setState(() => _sending = false);
    if (result == null) return;
    if (result.queued) {
      await messageDialog(context, 'Product display', 'No connection -- the photos are saved and will be sent automatically.');
    } else if (!result.envelope.isSuccess) {
      await messageDialog(context, 'Product display', 'Not accepted: ${result.envelope.message}');
      return;
    }
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final masterData = context.watch<MasterDataState>();
    final params = masterData.parameters;
    final standard = displayStandardFor(masterData.displayStandards, widget.ctx.raw);
    final reference = standard?.referenceBytes;
    final canTakeMore = _photos.length < params.displayCheckMaxPhotos;
    return Scaffold(
      body: Column(
        children: [
          PageHeader(
            title: 'Product display',
            subtitle: widget.ctx.text('outlet_name'),
            onBack: () => Navigator.of(context).maybePop(),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
              children: [
                if (standard == null)
                  const NoteBanner(
                    icon: Icons.info_outline,
                    text: 'No display standard is set up for this outlet\'s channel. Take photos of the display.',
                  )
                else ...[
                  Text('Standard: ${standard.name}', style: AppText.section),
                  if ((standard.instructions ?? '').isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(standard.instructions!, style: AppText.caption),
                  ],
                  if (reference != null) ...[
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Image.memory(reference, key: const Key('displayReference'), height: 200, fit: BoxFit.cover),
                    ),
                    const SizedBox(height: 4),
                    const Text('Reference: how the display should look', style: AppText.caption),
                  ],
                ],
                const SizedBox(height: 16),
                Text('Your photos (${_photos.length} of ${params.displayCheckMinPhotos}'
                    '${params.displayCheckMaxPhotos > params.displayCheckMinPhotos ? '-${params.displayCheckMaxPhotos}' : ''})',
                    style: AppText.section),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (var i = 0; i < _photos.length; i++)
                      Stack(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.memory(_photos[i].bytes,
                                key: Key('displayPhoto-$i'), width: 104, height: 104, fit: BoxFit.cover),
                          ),
                          Positioned(
                            right: 2,
                            top: 2,
                            child: IconButton.filledTonal(
                              tooltip: 'Remove photo',
                              iconSize: 18,
                              onPressed: () => setState(() => _photos.removeAt(i)),
                              icon: const Icon(Icons.close),
                            ),
                          ),
                        ],
                      ),
                    if (canTakeMore)
                      SizedBox(
                        width: 104,
                        height: 104,
                        child: OutlinedButton(
                          key: const Key('displayTakePhoto'),
                          onPressed: _opening ? null : _take,
                          style: OutlinedButton.styleFrom(padding: EdgeInsets.zero),
                          child: _opening
                              ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                              : const Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [Icon(Icons.photo_camera_outlined), SizedBox(height: 4), Text('Take photo')],
                                ),
                        ),
                      ),
                  ],
                ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(_error!, style: const TextStyle(color: AppColors.danger, fontSize: 13)),
                ],
                if (standard != null && standard.checklist.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  const Text('Checklist', style: AppText.section),
                  const SizedBox(height: 6),
                  SfaCard(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(
                      children: [
                        for (final item in standard.checklist)
                          CheckboxListTile(
                            key: Key('displayItem-$item'),
                            value: _answers[item] == true,
                            onChanged: (v) => setState(() => _answers[item] = v == true),
                            title: Text(item, style: const TextStyle(fontSize: 14)),
                            controlAffinity: ListTileControlAffinity.leading,
                            dense: true,
                          ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                TextField(
                  key: const Key('displayRemarks'),
                  controller: _remarks,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Remarks', hintText: 'Required when an item is not met'),
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: BottomBar(
        child: FilledButton(
          key: const Key('displaySend'),
          onPressed: _sending ? null : () => _send(standard),
          child: Text(_sending ? 'Sending...' : 'Send display check'),
        ),
      ),
    );
  }
}
