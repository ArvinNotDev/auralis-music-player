import 'package:flutter/material.dart';

void main() => runApp(const AuralisApp());

class AuralisApp extends StatefulWidget {
  const AuralisApp({super.key});

  @override
  State<AuralisApp> createState() => _AuralisAppState();
}

class _AuralisAppState extends State<AuralisApp> {
  ThemeMode _themeMode = ThemeMode.dark;

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFFB5F36A);
    return MaterialApp(
      title: 'Auralis',
      debugShowCheckedModeBanner: false,
      themeMode: _themeMode,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: seed),
        scaffoldBackgroundColor: const Color(0xFFF6F7F3),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(
          seedColor: seed,
          brightness: Brightness.dark,
          surface: const Color(0xFF151713),
        ),
        scaffoldBackgroundColor: const Color(0xFF10110F),
      ),
      home: AuralisShell(
        themeMode: _themeMode,
        onThemeChanged: (mode) => setState(() => _themeMode = mode),
      ),
    );
  }
}

enum LibraryPage { home, songs, albums, artists, playlists }

class AuralisShell extends StatefulWidget {
  const AuralisShell({
    required this.themeMode,
    required this.onThemeChanged,
    super.key,
  });

  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeChanged;

  @override
  State<AuralisShell> createState() => _AuralisShellState();
}

class _AuralisShellState extends State<AuralisShell> {
  LibraryPage _page = LibraryPage.home;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 760;
    final destinations = <(LibraryPage, IconData, String)>[
      (LibraryPage.home, Icons.grid_view_rounded, 'Overview'),
      (LibraryPage.songs, Icons.music_note_rounded, 'Songs'),
      (LibraryPage.albums, Icons.album_rounded, 'Albums'),
      (LibraryPage.artists, Icons.people_alt_rounded, 'Artists'),
      (LibraryPage.playlists, Icons.queue_music_rounded, 'Playlists'),
    ];
    final selectedIndex = destinations.indexWhere((item) => item.$1 == _page);
    return Scaffold(
      body: SafeArea(
        child: Row(
          children: [
            if (wide)
              _Sidebar(
                destinations: destinations,
                selectedIndex: selectedIndex,
                onSelected: (index) =>
                    setState(() => _page = destinations[index].$1),
                onSettings: () => _openSettings(context),
              ),
            Expanded(
              child: Column(
                children: [
                  _TopBar(
                    title: _page.label,
                    onSettings: () => _openSettings(context),
                  ),
                  Expanded(child: _LibraryContent(page: _page)),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: selectedIndex,
              onDestinationSelected: (index) =>
                  setState(() => _page = destinations[index].$1),
              destinations: destinations
                  .map(
                    (item) => NavigationDestination(
                      icon: Icon(item.$2),
                      label: item.$3,
                    ),
                  )
                  .toList(),
            ),
    );
  }

  void _openSettings(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Appearance', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            for (final mode in ThemeMode.values)
              RadioListTile<ThemeMode>(
                value: mode,
                groupValue: widget.themeMode,
                title: Text(switch (mode) {
                  ThemeMode.system => 'System',
                  ThemeMode.light => 'Light',
                  ThemeMode.dark => 'Dark',
                }),
                onChanged: (value) {
                  if (value != null) widget.onThemeChanged(value);
                  Navigator.pop(context);
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
    required this.onSettings,
  });

  final List<(LibraryPage, IconData, String)> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SizedBox(
      width: 248,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 12, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 8, 34),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: colors.primary,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(
                      Icons.graphic_eq_rounded,
                      color: colors.onPrimary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    'auralis',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.5,
                    ),
                  ),
                ],
              ),
            ),
            Text(
              'YOUR LIBRARY',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: colors.onSurfaceVariant,
                letterSpacing: 1.3,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            for (var i = 0; i < destinations.length; i++)
              _NavItem(
                icon: destinations[i].$2,
                label: destinations[i].$3,
                selected: i == selectedIndex,
                onTap: () => onSelected(i),
              ),
            const Spacer(),
            _NavItem(
              icon: Icons.settings_rounded,
              label: 'Settings',
              onTap: onSettings,
            ),
            const SizedBox(height: 10),
            Text(
              'YOUR MUSIC, YOUR SPACE',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelSmall
                  ?.copyWith(color: colors.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.selected = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: ListTile(
      selected: selected,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      leading: Icon(icon),
      title: Text(label),
      onTap: onTap,
    ),
  );
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.title, required this.onSettings});
  final String title;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 18, 24, 10),
    child: Row(
      children: [
        if (MediaQuery.sizeOf(context).width < 760)
          const Icon(Icons.graphic_eq_rounded, size: 22),
        if (MediaQuery.sizeOf(context).width < 760) const SizedBox(width: 10),
        Text(
          title,
          style: Theme.of(context).textTheme.titleLarge
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        const Spacer(),
        IconButton(
          onPressed: onSettings,
          tooltip: 'Settings',
          icon: const Icon(Icons.tune_rounded),
        ),
      ],
    ),
  );
}

class _LibraryContent extends StatelessWidget {
  const _LibraryContent({required this.page});
  final LibraryPage page;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final isOverview = page == LibraryPage.home;
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            constraints.maxWidth < 600 ? 20 : 32,
            20,
            32,
            40,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (isOverview) ...[
                Text(
                  'A little more room\nfor the music you love.',
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    height: 1.15,
                    letterSpacing: -1,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Your personal library, ready when you are.',
                  style: Theme.of(context).textTheme.bodyLarge
                      ?.copyWith(color: colors.onSurfaceVariant),
                ),
                const SizedBox(height: 30),
                LayoutBuilder(
                  builder: (context, size) {
                    final count = size.maxWidth >= 900
                        ? 3
                        : size.maxWidth >= 560
                        ? 2
                        : 1;
                    return GridView.count(
                      crossAxisCount: count,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                      childAspectRatio: count == 1 ? 3.3 : 2.15,
                      children: const [
                        _StatCard(
                          icon: Icons.music_note_rounded,
                          label: 'Songs',
                          value: '—',
                        ),
                        _StatCard(
                          icon: Icons.album_rounded,
                          label: 'Albums',
                          value: '—',
                        ),
                        _StatCard(
                          icon: Icons.people_alt_rounded,
                          label: 'Artists',
                          value: '—',
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 34),
              ],
              Row(
                children: [
                  Text(
                    isOverview ? 'Your library' : page.label,
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const Spacer(),
                ],
              ),
              const SizedBox(height: 10),
              _EmptyLibrary(colors: colors),
            ],
          ),
        );
      },
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.icon,
    required this.label,
    required this.value,
  });
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      elevation: 0,
      color: colors.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            Icon(icon, color: colors.primary),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                label,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            Text(
              value,
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyLibrary extends StatelessWidget {
  const _EmptyLibrary({required this.colors});
  final ColorScheme colors;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    constraints: const BoxConstraints(minHeight: 250),
    decoration: BoxDecoration(
      color: colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: colors.outlineVariant.withValues(alpha: 0.35)),
    ),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            color: colors.primaryContainer,
            shape: BoxShape.circle,
          ),
          child: Icon(
            Icons.library_music_rounded,
            size: 28,
            color: colors.onPrimaryContainer,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'Your library is waiting',
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Text(
          'Add a folder or a few tracks to get started.',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(color: colors.onSurfaceVariant),
        ),
        const SizedBox(height: 16),
        Text(
          'Music import is being prepared.',
          style: Theme.of(context).textTheme.labelMedium
              ?.copyWith(color: colors.onSurfaceVariant),
        ),
      ],
    ),
  );
}

extension on LibraryPage {
  String get label => switch (this) {
    LibraryPage.home => 'Overview',
    LibraryPage.songs => 'Songs',
    LibraryPage.albums => 'Albums',
    LibraryPage.artists => 'Artists',
    LibraryPage.playlists => 'Playlists',
  };
}
