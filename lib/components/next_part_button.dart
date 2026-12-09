import 'package:cuan_app/components/app_button.dart';
import 'package:cuan_app/data/model/vbl_models.dart';
import 'package:flutter/material.dart';

/// Di bawah video Lessons: lanjut ke part berikutnya (tanpa putar otomatis),
/// atau keterangan part terakhir + daftar part.
class NextPartButton extends StatelessWidget {
  const NextPartButton({
    super.key,
    required this.next,
    required this.onNext,
    required this.onAllParts,
  });

  final VblPlaylistVideoItem? next;
  final VoidCallback onNext;
  final VoidCallback onAllParts;

  @override
  Widget build(BuildContext context) {
    final n = next;
    if (n != null) {
      return AppButton(
        label: 'Part berikutnya: ${n.title}',
        icon: Icons.skip_next_rounded,
        onPressed: onNext,
      );
    }
    final t = Theme.of(context);
    return Row(
      children: [
        Icon(Icons.flag_rounded, size: 18, color: t.colorScheme.primary),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            'Ini part terakhir',
            style: t.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        TextButton(
          onPressed: onAllParts,
          child: const Text('Lihat semua part'),
        ),
      ],
    );
  }
}
