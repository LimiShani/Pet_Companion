import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Counts the times the app came back to the front. A provider that
/// watches it loads again then: what changed while the phone was in a
/// pocket (new messages) shows without a pull to refresh.
///
/// A plain observer, not an AppLifecycleListener: that one asserts every
/// step of the way back (paused, inactive, resumed), and some platforms
/// and tests skip one.
class AppResumes extends Notifier<int> {
  @override
  int build() {
    final observer = _ResumeObserver(() => state++);
    WidgetsBinding.instance.addObserver(observer);
    ref.onDispose(() => WidgetsBinding.instance.removeObserver(observer));
    return 0;
  }
}

class _ResumeObserver with WidgetsBindingObserver {
  _ResumeObserver(this.onResume);

  final VoidCallback onResume;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) onResume();
  }
}

final appResumesProvider = NotifierProvider<AppResumes, int>(AppResumes.new);
