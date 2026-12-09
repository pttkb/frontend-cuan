import 'package:cuan_app/components/app_button.dart';
import 'package:cuan_app/components/state_views.dart';
import 'package:flutter/material.dart';

/// Tab Watchlist tanpa saham: jelaskan cara menambah dan beri jalan pintas ke pencarian.
class WatchlistEmptyState extends StatelessWidget {
  const WatchlistEmptyState({super.key, required this.onSearch});

  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) => EmptyState(
    icon: Icons.star_border_rounded,
    title: 'Watchlist masih kosong',
    message: 'Tekan bintang di halaman saham untuk menambahkannya.',
    action: AppButton(label: 'Cari saham', expand: false, onPressed: onSearch),
  );
}
