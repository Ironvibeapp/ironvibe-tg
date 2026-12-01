part of 'package:fitness_app/main.dart';

void main() async {
  try {
    await _ironVibeStart();
  } catch (err, st) {
    debugPrint('IronVibe start failed: $err\n$st');
    IronVibeTelegram.showBoot('Could not open: $err');
  }
}

Future<void> _ironVibeStart() async {
  WidgetsFlutterBinding.ensureInitialized();
  await _ironVibeWaitForNonZeroView();
  await IronVibeTelegram.boot();
  if (IronVibeTelegram.deviceRaw != null) {
    await IronVibeStore.useChunked(
      IronVibeTelegram.deviceRaw!,
      name: 'device_storage',
    );
  } else {
    await IronVibeStore.init();
  }
  IronVibeSync.onRemoteApplied = DataService.loadData;
  unawaited(IronVibeTimerSounds.initialize());
  await DataService.loadData();
  await ironVibeLoadThemePreference();
  await ironVibeRemindersStart();
  await ironVibeRefreshReminders();
  IronVibeTelegram.applyChrome(ironVibeThemeMode.value);
  unawaited(IronVibeSync.start());
  SystemChrome.setSystemUIOverlayStyle(ironVibeSystemOverlayFor(ironVibeThemeMode.value));
  final spike = Uri.base.queryParameters.containsKey('spike');
  runApp(IronVibeApp(home: spike ? const IronVibeSpikeScreen() : const HomeScreen()));
}

Future<void> _ironVibeWaitForNonZeroView() async {
  for (var i = 0; i < 40; i++) {
    final view = WidgetsBinding.instance.platformDispatcher.implicitView;
    if (view != null && view.physicalSize.width > 0 && view.physicalSize.height > 0) {
      return;
    }
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
}

class IronVibeApp extends StatelessWidget {
  const IronVibeApp({super.key, this.home = const HomeScreen()});

  final Widget home;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: ironVibeThemeMode,
      builder: (context, mode, _) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          IronVibeTelegram.hideBoot();
          SystemChrome.setSystemUIOverlayStyle(ironVibeSystemOverlayFor(mode));
          IronVibeTelegram.applyChrome(mode);
        });
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          navigatorKey: ironVibeNavigatorKey,
          navigatorObservers: [IronVibeTelegram.navObserver],
          themeAnimationDuration: Duration.zero,
          title: 'IronVibe',
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: const [
            Locale('en'),
            Locale('ru'),
            Locale('ar'),
            Locale('de'),
            Locale('es'),
            Locale('fr'),
            Locale('hi'),
            Locale('it'),
            Locale('pl'),
            Locale('pt'),
            Locale('uk'),
            Locale('zh'),
          ],
          localeListResolutionCallback: (List<Locale>? preferred, Iterable<Locale> supported) {
            return basicLocaleListResolution(preferred ?? <Locale>[], supported);
          },
          theme: ironVibeBuildTheme(Brightness.light),
          darkTheme: ironVibeBuildTheme(Brightness.dark),
          themeMode: mode,
          home: home,
        );
      },
    );
  }
}

/// Солнце слева (светлая тема), луна справа (тёмная). Компактный переключатель в стиле приложения.
class _IronVibeThemeToggle extends StatelessWidget {
  const _IronVibeThemeToggle();

  static const double _w = 118;
  static const double _h = 32;
  static const double _pad = 3;

  @override
  Widget build(BuildContext context) {
    final pal = IronVibePalette.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final thumbW = (_w - _pad * 3) / 2;

    return Semantics(
      button: true,
      toggled: isDark,
      label: isDark ? 'Dark theme' : 'Light theme',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => ironVibeSetThemeMode(isDark ? ThemeMode.light : ThemeMode.dark),
          borderRadius: BorderRadius.circular(_h / 2),
          child: SizedBox(
            width: _w,
            height: _h,
            child: Stack(
              alignment: Alignment.center,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: pal.toggleTrack,
                    borderRadius: BorderRadius.circular(_h / 2),
                    border: Border.all(color: pal.toggleBorder, width: 1),
                  ),
                  child: const SizedBox.expand(),
                ),
                AnimatedPositioned(
                  duration: Duration.zero,
                  curve: Curves.easeOutCubic,
                  left: isDark ? _w - _pad - thumbW : _pad,
                  top: _pad,
                  width: thumbW,
                  height: _h - _pad * 2,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: pal.toggleThumb,
                      borderRadius: BorderRadius.circular((_h - _pad * 2) / 2),
                      border: Border.all(color: pal.borderSubtle, width: 1),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF000000).withValues(alpha: 0.12),
                          blurRadius: 5,
                          offset: const Offset(0, 1.5),
                        ),
                      ],
                    ),
                  ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: Center(
                        child: Icon(
                          Icons.wb_sunny_rounded,
                          size: 17,
                          color: isDark ? pal.textMuted : kIronVibeAccent,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Center(
                        child: Icon(
                          Icons.nightlight_round,
                          size: 16,
                          color: isDark ? const Color(0xFFB0BEC5) : pal.textMuted,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool _backupNudgeChecked = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_maybeShowWorkoutRecoveryDialog());
    });
  }

  Animation<double> _stagger(double begin, double end) {
    assert(begin <= end);
    return kAlwaysCompleteAnimation;
  }

  Future<void> _maybeShowWorkoutRecoveryDialog() async {
    final draft = activeWorkoutDraft;
    if (draft == null || !draft.hasRecoverableContent) {
      if (mounted) unawaited(_maybeShowBackupNudge());
      return;
    }

    final l = AppLocalizations.of(context)!;
    final action = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        final dpal = IronVibePalette.of(ctx);
        return AlertDialog(
          backgroundColor: dpal.dialog,
          shape: ironVibeDialogShape(dpal),
          title: Text(
            l.workoutRecoveryTitle,
            style: TextStyle(
              color: dpal.textPrimary,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
          content: Text(
            l.workoutRecoveryMessage,
            style: TextStyle(color: dpal.textSecondary),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(
                l.workoutRecoveryDelete,
                style: const TextStyle(
                  color: Colors.red,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(
                l.workoutRecoveryContinue,
                style: TextStyle(
                  color: dpal.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        );
      },
    );
    if (!mounted) return;

    if (action == true) {
      await ironVibeArmUpcomingReminders(context);
      if (!mounted) return;
      _resumeWorkoutFromDraft(draft);
      return;
    } else if (action == false) {
      await DataService.clearActiveWorkoutDraft();
    }
    if (mounted) unawaited(_maybeShowBackupNudge());
  }

  Future<void> _maybeShowBackupNudge() async {
    if (_backupNudgeChecked || !mounted) return;
    _backupNudgeChecked = true;
    await ironVibeMaybeShowBackupNudge(context);
    if (!mounted) return;
    await ironVibeArmUpcomingReminders(context);
  }

  void _resumeWorkoutFromDraft(ActiveWorkoutDraft draft) {
    switch (draft.kind) {
      case ActiveWorkoutDraftKind.personal:
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => WorkoutSessionScreen(
              targetDate: draft.targetDate,
              restoredDraft: draft,
            ),
          ),
        );
        break;
      case ActiveWorkoutDraftKind.trainer:
        final session = ironVibeFindTrainerSessionForDraft(draft);
        if (session == null) {
          unawaited(DataService.clearActiveWorkoutDraft());
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(AppLocalizations.of(context)!.workoutRecoverySessionMissing),
              duration: const Duration(seconds: 3),
            ),
          );
          return;
        }
        if (ironVibeTrainerSessionIsCompleted(session)) {
          unawaited(DataService.clearActiveWorkoutDraft());
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => TrainerWorkoutSessionScreen(
                session: session,
                mode: TrainerSessionUiMode.history,
              ),
            ),
          );
          return;
        }
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => TrainerWorkoutSessionScreen(
              session: session,
              restoredDraft: draft,
              mode: TrainerSessionUiMode.live,
            ),
          ),
        );
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final pal = IronVibePalette.of(context);
    final l = AppLocalizations.of(context)!;
    return Scaffold(
      body: SafeArea(
        top: true,
        bottom: true,
        left: true,
        right: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _ironVibeTopBarMaterial(context),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  return SingleChildScrollView(
                    physics: const ClampingScrollPhysics(),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: constraints.maxHeight,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(22, 8, 22, 16),
                        child: Align(
                          alignment: Alignment.center,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 400),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                IronVibeEnter(
                                  animation: _stagger(0.0, 0.46),
                                  child: Text(
                                    l.appName.toUpperCase(),
                                    textAlign: TextAlign.center,
                                    style: (theme.displayMedium ??
                                            const TextStyle(fontSize: 48))
                                        .copyWith(
                                      color: pal.textPrimary,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: 4.0,
                                      height: 1.1,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                IronVibeEnter(
                                  animation: _stagger(0.06, 0.50),
                                  child: Text(
                                    l.slogan,
                                    textAlign: TextAlign.center,
                                    style: (theme.headlineSmall ??
                                            const TextStyle(fontSize: 24))
                                        .copyWith(
                                      color: pal.textSecondary,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 3.0,
                                      height: 1.2,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 36),
                                IronVibeEnter(
                                  animation: _stagger(0.10, 0.58),
                                  child: IronVibePrimaryCta(
                                    label: ironVibeSentenceCase(l.trainSelf),
                                    icon: Icons.person_rounded,
                                    onPressed: () {
                                      Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (context) =>
                                              const AthleteScreen(),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                                const SizedBox(height: 14),
                                IronVibeEnter(
                                  animation: _stagger(0.16, 0.62),
                                  child: IronVibeSecondaryCta(
                                    label: ironVibeSentenceCase(l.trainOthers),
                                    icon: Icons.groups_rounded,
                                    onPressed: () {
                                      Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (context) =>
                                              const TrainerScreen(),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 28,
                                    horizontal: 12,
                                  ),
                                  child: IronVibeEnter(
                                    animation: _stagger(0.22, 0.68),
                                    child: ironVibeFadeRule(pal),
                                  ),
                                ),
                                IronVibeEnter(
                                  animation: _stagger(0.28, 0.78),
                                  child: IronVibeNavTile(
                                    icon: Icons.menu_book_rounded,
                                    label: ironVibeSentenceCase(
                                      l.instructionButton,
                                    ),
                                    horizontal: true,
                                    onPressed: () {
                                      Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (context) =>
                                              const InstructionScreen(),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                                const SizedBox(height: 22),
                                IronVibeEnter(
                                  animation: _stagger(0.36, 0.86),
                                  child: const Center(
                                    child: _IronVibeThemeToggle(),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Center(
              child: GestureDetector(
                onLongPress: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const IronVibeSpikeScreen(),
                    ),
                  );
                },
                child: Text(
                  'v $kAppVersion ($kAppBuildNumber)',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: pal.textMuted.withValues(alpha: 0.65),
                    fontSize: 12,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ),
          ),
          const _IronVibeSyncBadge(),
          const _HomeFooter(),
        ],
      ),
      ),
    );
  }
}

class _IronVibeSyncBadge extends StatelessWidget {
  const _IronVibeSyncBadge();

  @override
  Widget build(BuildContext context) {
    final pal = IronVibePalette.of(context);
    final l = AppLocalizations.of(context)!;
    return ValueListenableBuilder<IronVibeSyncUi>(
      valueListenable: IronVibeSync.ui,
      builder: (context, status, _) {
        final text = switch (status) {
          IronVibeSyncUi.localOnly => l.syncStatusOnDevice,
          IronVibeSyncUi.pending => l.syncStatusWillSync,
          IronVibeSyncUi.syncing => l.syncStatusSyncing,
          IronVibeSyncUi.synced => l.syncStatusSynced,
        };
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: pal.textMuted.withValues(alpha: 0.8),
              fontSize: 11,
              letterSpacing: 0.2,
            ),
          ),
        );
      },
    );
  }
}

class _HomeFooter extends StatelessWidget {
  const _HomeFooter();

  static final _website = Uri.parse('https://ironvibe.app');
  static final _telegram = Uri.parse('https://t.me/IronVibeapp');
  static final _email = Uri.parse('mailto:support@ironvibe.app');
  static final _privacy = Uri.parse('https://ironvibe.app/privacy/');

  @override
  Widget build(BuildContext context) {
    final pal = IronVibePalette.of(context);
    final l = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 22),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _footerPair(
                pal,
                _FooterLink(label: l.footerWebsite, uri: _website),
                _FooterLink(label: 't.me/IronVibeapp', uri: _telegram),
              ),
              const SizedBox(height: 8),
              _footerPair(
                pal,
                _FooterLink(
                  label: 'support@ironvibe.app',
                  uri: _email,
                ),
                _FooterLink(label: l.footerPrivacyPolicy, uri: _privacy),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _footerPair(IronVibePalette pal, Widget left, Widget right) {
    return Row(
      children: [
        Expanded(child: left),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Text(
            '·',
            style: TextStyle(
              color: pal.textMuted.withValues(alpha: 0.38),
              fontSize: 11,
              height: 1,
            ),
          ),
        ),
        Expanded(child: right),
      ],
    );
  }
}

class _FooterLink extends StatelessWidget {
  final String label;
  final Uri uri;

  const _FooterLink({required this.label, required this.uri});

  @override
  Widget build(BuildContext context) {
    final pal = IronVibePalette.of(context);
    final linkColor = pal.textMuted;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          unawaited(IronVibeTelegram.openUrl(uri));
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 2),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: linkColor,
              fontSize: 11,
              height: 1.25,
              letterSpacing: 0.15,
              decoration: TextDecoration.underline,
              decorationColor: linkColor.withValues(alpha: 0.55),
              decorationThickness: 1,
            ),
          ),
        ),
      ),
    );
  }
}
