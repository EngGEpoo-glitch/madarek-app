import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/borhan_theme.dart';
import '../../../../shared/drive_image_link.dart';

/// A question's Drive image, shown inside the app and nowhere else.
///
/// The student sees the picture above the choices and can tap it to zoom
/// in-app. There is no download, no opening the link, no share sheet and
/// no long-press save: the gesture is swallowed, the share link is never
/// rendered as text, and the address the image loads from is rebuilt from
/// the stored file id on a fixed Drive host. When the image cannot load
/// (usually the Drive sharing is not «anyone with the link»), a clear
/// placeholder says so and offers a reload instead of a blank space.
class QuestionImage extends StatelessWidget {
  const QuestionImage({super.key, required this.imageDriveId});

  final String? imageDriveId;

  @override
  Widget build(BuildContext context) {
    final url = driveImageDisplayUrl(imageDriveId);
    if (url == null) return const SizedBox.shrink();
    return Semantics(
      label: 'صورة السؤال، اضغط عليها للتكبير',
      button: true,
      child: GestureDetector(
        key: const Key('question-image'),
        onTap: () => _openZoom(context, url),
        // Swallowed on purpose: a long press must not offer to save or
        // share the picture.
        onLongPress: () {},
        child: ClipRRect(
          borderRadius: BorderRadius.circular(BorhanRadius.tile),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 260),
            child: _ReloadableImage(url: url),
          ),
        ),
      ),
    );
  }

  Future<void> _openZoom(BuildContext context, String url) {
    final colors = BorhanColors.of(context);
    return showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        key: const Key('question-image-zoom'),
        insetPadding: const EdgeInsets.all(12),
        backgroundColor: colors.card,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'صورة السؤال',
                    style: TextStyle(
                      color: colors.ink,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'إغلاق',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: Icon(Icons.close_rounded, color: colors.ink),
                ),
              ],
            ),
            Flexible(
              child: InteractiveViewer(
                minScale: 1,
                maxScale: 5,
                child: GestureDetector(
                  onLongPress: () {},
                  child: _ReloadableImage(url: url),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                'كبّر الصورة بصوابعك جوه التطبيق.',
                style: TextStyle(color: colors.muted, fontSize: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The image itself, with a loading state and a reloadable failure state.
/// The address is never shown as text, in success or in failure.
class _ReloadableImage extends StatefulWidget {
  const _ReloadableImage({required this.url});

  final String url;

  @override
  State<_ReloadableImage> createState() => _ReloadableImageState();
}

class _ReloadableImageState extends State<_ReloadableImage> {
  int _attempt = 0;

  Future<void> _reload() async {
    await NetworkImage(widget.url).evict();
    if (mounted) setState(() => _attempt++);
  }

  @override
  Widget build(BuildContext context) {
    final colors = BorhanColors.of(context);
    return Image.network(
      widget.url,
      key: ValueKey('${widget.url}#$_attempt'),
      width: double.infinity,
      fit: BoxFit.contain,
      semanticLabel: 'صورة السؤال',
      loadingBuilder: (context, child, progress) {
        if (progress == null) return child;
        return Container(
          height: 180,
          color: colors.inset,
          alignment: Alignment.center,
          child: CircularProgressIndicator(color: colors.goldDeep),
        );
      },
      errorBuilder: (context, error, stackTrace) => Container(
        key: const Key('question-image-error'),
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        color: colors.inset,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.image_not_supported_outlined,
              size: 40,
              color: colors.muted,
            ),
            const SizedBox(height: 10),
            Text(
              'الصورة ما حملتش.',
              style: TextStyle(color: colors.ink, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(
              'اتأكد من النت وحاول تاني. لو فضلت كده، قول لمدرسك يراجع '
              'مشاركة الصورة.',
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.muted, height: 1.5),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              key: const Key('question-image-reload'),
              onPressed: _reload,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('إعادة تحميل الصورة'),
            ),
          ],
        ),
      ),
    );
  }
}
