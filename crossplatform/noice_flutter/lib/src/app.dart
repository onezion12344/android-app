import 'package:material_ui/material_ui.dart';

import 'audio/sound_mixer.dart';
import 'data/library_repository.dart';
import 'models/library_manifest.dart';
import 'ui/about_screen.dart';
import 'ui/focus_screen.dart';
import 'ui/library_screen.dart';
import 'ui/mixer_bar.dart';
import 'ui/noise_screen.dart';
import 'ui/theme.dart';

class NoiceApp extends StatelessWidget {
  const NoiceApp({super.key, required this.mixer});

  final SoundMixer mixer;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Noice',
      debugShowCheckedModeBanner: false,
      theme: buildNoiceTheme(),
      home: _ManifestGate(mixer: mixer),
    );
  }
}

class _ManifestGate extends StatefulWidget {
  const _ManifestGate({required this.mixer});

  final SoundMixer mixer;

  @override
  State<_ManifestGate> createState() => _ManifestGateState();
}

class _ManifestGateState extends State<_ManifestGate> {
  static const _repository = LibraryRepository();
  late Future<LibraryManifest> _manifest;

  @override
  void initState() {
    super.initState();
    _manifest = _repository.loadBundled();
  }

  void _retry() {
    setState(() {
      _manifest = _repository.loadBundled();
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<LibraryManifest>(
      future: _manifest,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _ErrorScreen(error: snapshot.error!, onRetry: _retry);
        }
        if (!snapshot.hasData) {
          return const _SplashScreen();
        }
        return _AppShell(manifest: snapshot.data!, mixer: widget.mixer);
      },
    );
  }
}

class _AppShell extends StatefulWidget {
  const _AppShell({required this.manifest, required this.mixer});

  final LibraryManifest manifest;
  final SoundMixer mixer;

  @override
  State<_AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<_AppShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final pages = [
      LibraryScreen(manifest: widget.manifest, mixer: widget.mixer),
      const NoiseScreen(),
      const FocusScreen(),
      AboutScreen(manifest: widget.manifest),
    ];

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: IndexedStack(index: _index, children: pages),
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          MixerBar(mixer: widget.mixer),
          NavigationBar(
            selectedIndex: _index,
            onDestinationSelected: (index) => setState(() => _index = index),
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.library_music_outlined),
                selectedIcon: Icon(Icons.library_music_rounded),
                label: 'Library',
              ),
              NavigationDestination(
                icon: Icon(Icons.waves_outlined),
                selectedIcon: Icon(Icons.waves_rounded),
                label: 'Noise',
              ),
              NavigationDestination(
                icon: Icon(Icons.self_improvement_outlined),
                selectedIcon: Icon(Icons.self_improvement_rounded),
                label: 'Focus',
              ),
              NavigationDestination(
                icon: Icon(Icons.info_outline_rounded),
                selectedIcon: Icon(Icons.info_rounded),
                label: 'About',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SplashScreen extends StatelessWidget {
  const _SplashScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Noice',
              style: Theme.of(context).textTheme.displayMedium
                  ?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -1.5),
            ),
            const SizedBox(height: 18),
            const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorScreen extends StatelessWidget {
  const _ErrorScreen({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline_rounded, size: 42),
              const SizedBox(height: 16),
              Text(
                'Could not load the sound library',
                style: Theme.of(context).textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                '$error',
                style: Theme.of(context).textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              FilledButton(onPressed: onRetry, child: const Text('Retry')),
            ],
          ),
        ),
      ),
    );
  }
}
