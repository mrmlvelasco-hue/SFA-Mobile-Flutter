import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_colors.dart';
import '../../core/app_theme.dart';
import '../../core/photo_service.dart';
import '../../core/ui.dart';
import '../master_data/master_data_state.dart';
import 'call_navigation.dart';

/// Start call photo (START_CALL_PHOTO_REQUIRED): take a photo of the outlet with the camera,
/// check it, then Use photo (pops with it) -- or Retake. Back without a photo: the call doesn't start.
class StartCallPhotoScreen extends StatefulWidget {
  const StartCallPhotoScreen({super.key, required this.ctx});
  final CallContext ctx;

  @override
  State<StartCallPhotoScreen> createState() => _StartCallPhotoScreenState();
}

class _StartCallPhotoScreenState extends State<StartCallPhotoScreen> {
  CapturedPhoto? _photo;
  bool _opening = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _take());
  }

  Future<void> _take() async {
    if (_opening) return;
    final params = context.read<MasterDataState>().parameters;
    setState(() {
      _opening = true;
      _error = null;
    });
    try {
      final photo = await PhotoService.instance
          .takePhoto(maxSizePx: params.startCallPhotoMaxSizePx, quality: params.startCallPhotoQuality);
      if (!mounted) return;
      setState(() => _photo = photo ?? _photo);
    } catch (e) {
      if (mounted) setState(() => _error = 'The camera could not be opened ($e). Check the camera permission.');
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final photo = _photo;
    return Scaffold(
      body: Column(
        children: [
          PageHeader(
            title: 'Start call photo',
            subtitle: widget.ctx.text('outlet_name'),
            onBack: () => Navigator.of(context).maybePop(),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
              children: [
                const NoteBanner(
                  icon: Icons.photo_camera_outlined,
                  text: 'Take a photo of the outlet (store front) to start the call. Only the camera can be used.',
                ),
                const SizedBox(height: 14),
                if (photo != null)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Image.memory(photo.bytes, key: const Key('photoPreview'), fit: BoxFit.cover),
                  )
                else
                  SfaCard(
                    child: SizedBox(
                      height: 220,
                      child: Center(
                        child: _opening
                            ? const CircularProgressIndicator()
                            : Text(_error ?? 'No photo yet.',
                                textAlign: TextAlign.center,
                                style: AppText.caption.copyWith(color: _error == null ? null : AppColors.danger)),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: BottomBar(
        child: Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                key: const Key('retakePhoto'),
                onPressed: _opening ? null : _take,
                icon: const Icon(Icons.photo_camera_outlined),
                label: Text(photo == null ? 'Open camera' : 'Retake'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                key: const Key('usePhoto'),
                onPressed: photo == null ? null : () => Navigator.of(context).pop(photo),
                child: const Text('Use photo'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
