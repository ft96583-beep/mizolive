import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/app_theme.dart';
import '../data/app_config.dart';
import '../data/catalog.dart';
import '../state/app_state.dart';
import '../services/api_service.dart';
import '../services/localization.dart';
import '../services/permissions_service.dart';
import '../widgets/camera_effects.dart';
import '../widgets/common.dart';
import '../widgets/local_camera.dart';
import 'live_approval_screen.dart';
import 'live_room_screen.dart';
import 'audio_room_screen.dart';

/// Go Live setup — three clear steps:
///  1. Preview (real front camera for video, animated cover for
///     audio) with a beauty-filter tint,
///  2. Details: title, category and audience,
///  3. Mode & start — Audio is the default (no camera needed);
///     Video asks for camera + microphone permission first, Audio
///     asks for the microphone. A denial shows a friendly inline
///     message and nothing starts.
/// Starting publishes via ApiService.createRoom; while the
/// streaming service is not connected the room opens as an honest
/// on-device preview with zero audience — nothing about it is
/// dressed up as real viewers.
class GoLiveScreen extends StatefulWidget {
  const GoLiveScreen({super.key});

  @override
  State<GoLiveScreen> createState() => _GoLiveScreenState();
}

class _GoLiveScreenState extends State<GoLiveScreen> {
  final _title = TextEditingController();
  String _category = 'Chat';
  String _audience = 'Public';
  bool _audioOnly = true; // default: audio room — koi camera nahi chahiye
  // Batch 8 (H-07): the shared working-effects pipeline —
  // Smooth beauty + colour effects with an intensity slider.
  int _effectIndex = 0;
  double _effectIntensity = 1.0;
  bool _starting = false;
  bool _cameraOn = false; // mounts the real camera preview (video mode)
  String? _permError;
  // Batch 6 (V1-F5): front/back flip for the setup preview.
  final ValueNotifier<bool> _useFront = ValueNotifier<bool>(true);

  /// Guest seats for the audio room (video issue #12). The host
  /// picks 2 / 4 / 6 / 8 / 16 / 32 (Batch 6, V1-F20) — capped by
  /// host level (seats grow with level; the bands are
  /// admin-managed in AppConfig).
  int _seatCount = AppConfig.defaultAudioSeats;

  /// Live goal (optional, 2026-11-29): the host picks a diamond
  /// target before going live — null = no goal. Presets come
  /// from the admin (`AppConfig.liveGoalDefaultTargets`); a
  /// custom value is clamped to `liveGoalMaxDiamonds`. The goal
  /// is set on the room AFTER createRoom succeeds (see _start).
  int? _goalTarget;
  final _goalCustom = TextEditingController();

  int get _maxSeats => AppConfig.seatsForLevel(AppState.instance.userLevel);

  @override
  void initState() {
    super.initState();
    // Fix 2: never start on a seat count this host's level cannot
    // use (the default was 8 even at Level 1, whose max is 2).
    if (_seatCount > _maxSeats) _seatCount = _maxSeats;
    // Agency + payout wiring (2026-11-29): ask the server for
    // the real live-approval status when Go Live opens, so an
    // admin decision made since last time is honoured here.
    unawaited(ApiService.getLiveApprovalStatus());
  }

  @override
  void dispose() {
    _title.dispose();
    _goalCustom.dispose();
    _useFront.dispose();
    super.dispose();
  }

  Host get _me {
    final s = AppState.instance;
    return Host(id: 'me', name: s.userName, username: s.userHandle, level: s.userLevel, followers: s.followers, seed: s.userSeed, country: 'PK', tagline: '', verified: s.isVerified);
  }

  void _setAudioOnly(bool audio) {
    setState(() {
      _audioOnly = audio;
      _permError = null;
      // The camera preview lives only while video mode is being
      // set up on this screen.
      _cameraOn = !audio;
    });
  }

  Future<void> _start() async {
    // Batch 2, system 2 — the FIRST live needs admin approval.
    // Approved hosts go straight through; everyone else sees
    // the request / pending / rejected flow first.
    if (AppState.instance.liveApprovalStatus != LiveApprovalStatus.approved) {
      final granted = await Navigator.of(context).push<bool>(
        MaterialPageRoute<bool>(builder: (_) => const LiveApprovalScreen()),
      );
      if (!mounted) return;
      if (granted != true || AppState.instance.liveApprovalStatus != LiveApprovalStatus.approved) return;
    }
    // Permissions first — the feature asks exactly what it needs.
    final perm = _audioOnly ? await PermissionsService.microphone() : await PermissionsService.cameraAndMicrophone();
    if (!mounted) return;
    if (perm == PermResult.denied) {
      setState(() => _permError = _audioOnly
          ? 'Microphone permission is needed for an audio room. Please allow it in your phone settings, then try again.'
          : 'Camera and microphone permission is needed for a video live. Please allow both in your phone settings, then try again.');
      return;
    }
    final title = _title.text.trim().isEmpty ? '${AppState.instance.userName} is live' : _title.text.trim();
    setState(() {
      _starting = true;
      _permError = null;
    });
    final r = await ApiService.createRoom(title, _category, _audioOnly);
    if (!mounted) return;
    setState(() => _starting = false);
    if (r.isError) {
      showAppSnack(context, r.message);
      return;
    }
    HapticFeedback.heavyImpact();
    AppState.instance.recordLiveHosted();
    // Batch 13 — the room id AND channel come from the server
    // (POST /rooms returns `roomId` + `channel` = the room's
    // `agora_channel`). A hard-coded id would put EVERY host in
    // one channel. Demo mode returns roomId 'preview' and no
    // channel — the room then falls back to its own id.
    final created = r.data ?? const {};
    final roomId = '${created['roomId'] ?? 'my-room'}';
    final channel = '${created['channel'] ?? roomId}';
    final room = LiveRoom(id: roomId, channel: channel, host: _me, title: title, category: _category, viewers: 0, seed: AppState.instance.userSeed, isAudio: _audioOnly);
    // Live goal (optional): set it on the room the server just
    // created, so the bar is live from the first second. A failed
    // set never blocks going live — the room still opens.
    if (_goalTarget != null) {
      final g = await ApiService.setLiveGoal(roomId: roomId, targetDiamonds: _goalTarget!);
      if (!mounted) return;
      if (g.isError) showAppSnack(context, 'Room is live, but the goal could not be set: ${g.message}');
    }
    // Release the setup camera before the room opens its own.
    setState(() => _cameraOn = false);
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => _audioOnly ? AudioRoomScreen(room: room, hostMode: true, seatCount: _seatCount) : LiveRoomScreen(room: room, hostMode: true),
    ));
    if (mounted && !_audioOnly) setState(() => _cameraOn = true);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance;
    return SafeArea(
      bottom: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 112),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FadeSlideIn(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(tr('live.goLive'), style: ts(24, FontWeight.w900, AppColors.textPrimary)),
                  const SizedBox(height: 4),
                  Text(tr('live.goLiveSubtitle'), style: ts(13, FontWeight.w500, AppColors.textSecondary)),
                ],
              ),
            ),
            const SizedBox(height: 18),
            // ---- STEP 1 · Preview ----
            FadeSlideIn(index: 1, child: _stepHeader(1, 'Preview')),
            const SizedBox(height: 10),
            FadeSlideIn(
              index: 1,
              child: Container(
                height: 300,
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(24), boxShadow: AppShadows.raised),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // Batch 8 (H-07): the preview runs through the
                    // shared effects pipeline (Smooth beauty etc.).
                    CameraEffects.apply(
                      effect: CameraEffects.all[_effectIndex],
                      intensity: _effectIntensity,
                      child: !_audioOnly && _cameraOn
                          ? LocalCameraView(useFront: _useFront, fallback: AnimatedCover(seed: s.userSeed, watermark: s.userName.isNotEmpty ? s.userName.characters.first.toUpperCase() : 'P'))
                          : AnimatedCover(seed: s.userSeed, watermark: s.userName.isNotEmpty ? s.userName.characters.first.toUpperCase() : 'P'),
                    ),
                    Positioned(
                      top: 12,
                      left: 12,
                      child: GlassPill(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(_audioOnly ? Icons.mic_rounded : Icons.videocam_rounded, size: 14, color: Colors.white),
                            const SizedBox(width: 5),
                            Text(_audioOnly ? 'Audio preview' : 'Preview', style: ts(11.5, FontWeight.w800, Colors.white)),
                          ],
                        ),
                      ),
                    ),
                    Positioned(
                      top: 12,
                      right: 12,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                        decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.38), borderRadius: BorderRadius.circular(9)),
                        child: Text('$_category • $_audience', style: ts(11.5, FontWeight.w800, Colors.white)),
                      ),
                    ),
                    // Batch 6 (V1-F5): flip the setup preview.
                    if (!_audioOnly && _cameraOn)
                      Positioned(
                        right: 12,
                        bottom: 12,
                        child: Pressable(
                          onTap: () => _useFront.value = !_useFront.value,
                          child: Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.45), shape: BoxShape.circle),
                            child: const Icon(Icons.flip_camera_ios_rounded, size: 20, color: Colors.white),
                          ),
                        ),
                      ),
                    Positioned(
                      left: 14,
                      bottom: 12,
                      child: Row(
                        children: [
                          AnimatedBuilder(animation: s, builder: (context, _) => const UserAvatar(size: 34)),
                          const SizedBox(width: 9),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(s.userName, style: ts(13.5, FontWeight.w800, Colors.white)),
                              Text(_audioOnly ? 'Audio room' : 'Video live', style: ts(11, FontWeight.w600, AppColors.onMediaMuted)),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            // ---- Effects (Batch 8, H-07) ----
            // Working effects with an intensity slider — the
            // preview above changes live. Saved media stays raw.
            FadeSlideIn(
              index: 2,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    height: 64,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: CameraEffects.all.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 10),
                      itemBuilder: (context, i) {
                        final f = CameraEffects.all[i];
                        final sel = i == _effectIndex;
                        return Pressable(
                          onTap: () => setState(() => _effectIndex = i),
                          child: Column(
                            children: [
                              AnimatedContainer(
                                duration: AppMotion.fast,
                                width: 42,
                                height: 42,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: LinearGradient(
                                    colors: [f.swatch == Colors.transparent ? AppColors.surfaceAlt : f.swatch, f.swatch == Colors.transparent ? AppColors.surface : f.swatch.withValues(alpha: 0.55)],
                                  ),
                                  border: Border.all(color: sel ? AppColors.primary : Colors.white, width: sel ? 2.6 : 1.4),
                                  boxShadow: AppShadows.card,
                                ),
                                child: f.name == 'Natural'
                                    ? Icon(Icons.block_rounded, size: 17, color: AppColors.textMuted)
                                    : f.isBeauty
                                        ? const Icon(Icons.face_retouching_natural_rounded, size: 19, color: Colors.white)
                                        : null,
                              ),
                              const SizedBox(height: 5),
                              Text(f.name, style: ts(10.5, FontWeight.w800, sel ? AppColors.primaryText : AppColors.textMuted)),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                  Row(
                    children: [
                      Text('Intensity', style: ts(11.5, FontWeight.w800, AppColors.textSecondary)),
                      Expanded(
                        child: Slider(
                          value: _effectIntensity,
                          min: 0,
                          max: 1,
                          divisions: 20,
                          activeColor: AppColors.primary,
                          onChanged: (v) => setState(() => _effectIntensity = v),
                        ),
                      ),
                      SizedBox(
                        width: 38,
                        child: Text('${(_effectIntensity * 100).round()}%', style: ts(11.5, FontWeight.w800, AppColors.primaryText), textAlign: TextAlign.right),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            // ---- STEP 2 · Details ----
            FadeSlideIn(index: 3, child: _stepHeader(2, 'Details')),
            const SizedBox(height: 10),
            FadeSlideIn(
              index: 3,
              child: SurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: _title,
                      decoration: InputDecoration(labelText: tr('live.title'), hintText: 'e.g. Evening music & chat', prefixIcon: Icon(Icons.title_rounded, size: 20)),
                    ),
                    const SizedBox(height: 16),
                    Text(tr('live.category'), style: ts(12.5, FontWeight.w800, AppColors.textSecondary)),
                    const SizedBox(height: 9),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: AppData.categories.where((c) => c != 'Popular' && c != 'Following' && c != 'New').map((c) {
                        final sel = c == _category;
                        return Pressable(
                          onTap: () => setState(() => _category = c),
                          child: AnimatedContainer(
                            duration: AppMotion.fast,
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                            decoration: BoxDecoration(
                              color: sel ? AppColors.primarySoft : AppColors.surfaceAlt,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: sel ? AppColors.primary : Colors.transparent, width: 1.4),
                            ),
                            child: Text(c, style: ts(12.5, FontWeight.w800, sel ? AppColors.primaryText : AppColors.textSecondary)),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 16),
                    Text(tr('live.audience'), style: ts(12.5, FontWeight.w800, AppColors.textSecondary)),
                    const SizedBox(height: 9),
                    Row(
                      children: [
                        Expanded(child: _choiceChip(Icons.public_rounded, tr('live.public'), _audience == 'Public', () => setState(() => _audience = 'Public'))),
                        const SizedBox(width: 9),
                        Expanded(child: _choiceChip(Icons.group_rounded, tr('live.followers'), _audience == 'Followers', () => setState(() => _audience = 'Followers'))),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),
            // ---- STEP 3 · Mode & start ----
            FadeSlideIn(index: 4, child: _stepHeader(3, 'Mode & start')),
            const SizedBox(height: 10),
            FadeSlideIn(
              index: 4,
              child: Row(
                children: [
                  Expanded(child: _modeCard(Icons.headphones, tr('live.audio'), 'Voice-only room', _audioOnly, () => _setAudioOnly(true))),
                  const SizedBox(width: 10),
                  Expanded(child: _modeCard(Icons.videocam_rounded, tr('live.video'), 'Camera live show', !_audioOnly, () => _setAudioOnly(false))),
                ],
              ),
            ),
            // ---- Guest seats (audio rooms only) ----
            if (_audioOnly) ...[
              const SizedBox(height: 14),
              FadeSlideIn(
                index: 5,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Guest seats', style: ts(12.5, FontWeight.w800, AppColors.textSecondary)),
                    const SizedBox(height: 9),
                    // Batch 8 (P0-1 — Hamza video #6): the seats row
                    // ran off the right edge ("32" half-visible).
                    // It scrolls horizontally now, so every option
                    // is reachable on any phone width.
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: AppConfig.audioSeatOptions.map((n) {
                        final allowed = n <= _maxSeats;
                        final sel = n == _seatCount;
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: Pressable(
                            onTap: () {
                              if (allowed) {
                                setState(() => _seatCount = n);
                              } else {
                                // Fix 2: a locked seat count now explains
                                // itself instead of silently ignoring the tap.
                                showAppSnack(context, 'Level ${AppState.instance.userLevel} opens up to $_maxSeats seats — reach a higher host level to unlock $n seats.');
                              }
                            },
                            child: AnimatedContainer(
                              duration: AppMotion.fast,
                              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 9),
                              decoration: BoxDecoration(
                                color: sel ? AppColors.primarySoft : AppColors.surfaceAlt,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: sel ? AppColors.primary : Colors.transparent, width: 1.4),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    '$n',
                                    style: ts(12.5, FontWeight.w800, sel ? AppColors.primaryText : (allowed ? AppColors.textSecondary : AppColors.textMuted)),
                                  ),
                                  if (!allowed) ...[
                                    const SizedBox(width: 3),
                                    Icon(Icons.lock_outline_rounded, size: 11, color: AppColors.textMuted),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    ),
                    const SizedBox(height: 7),
                    Text(
                      'Your level ${AppState.instance.userLevel} opens up to $_maxSeats seats. Seats grow with host level — bands are managed by the admin.',
                      style: ts(11.5, FontWeight.w500, AppColors.textMuted, height: 1.4),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 14),
            // ---- Live goal (optional) ----
            // Admin-gated: hidden entirely when the feature is
            // off. Presets are admin-managed; a custom value is
            // clamped to the admin max — never sent raw.
            if (AppConfig.liveGoalEnabled) ...[
              FadeSlideIn(
                index: 5,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Live goal (optional)', style: ts(12.5, FontWeight.w800, AppColors.textSecondary)),
                    const SizedBox(height: 9),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _goalChip('No goal', _goalTarget == null, () => setState(() {
                                _goalTarget = null;
                                _goalCustom.clear();
                              })),
                          ...AppConfig.liveGoalDefaultTargets.map((n) => _goalChip(
                                '$n',
                                _goalTarget == n,
                                () => setState(() {
                                  _goalTarget = n;
                                  _goalCustom.clear();
                                }),
                              )),
                        ],
                      ),
                    ),
                    const SizedBox(height: 9),
                    TextField(
                      controller: _goalCustom,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: 'Custom goal (diamonds)',
                        hintText: 'e.g. 250 — max ${AppConfig.liveGoalMaxDiamonds}',
                        prefixIcon: const Icon(Icons.diamond_rounded, size: 20),
                      ),
                      onChanged: (v) {
                        final n = int.tryParse(v.trim());
                        setState(() {
                          _goalTarget = n == null ? null : n.clamp(1, AppConfig.liveGoalMaxDiamonds);
                        });
                      },
                    ),
                    const SizedBox(height: 7),
                    Text(
                      'Viewers see a progress bar in the room — it moves only when real gifts arrive.',
                      style: ts(11.5, FontWeight.w500, AppColors.textMuted, height: 1.4),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
            ],
            FadeSlideIn(
              index: 5,
              child: GradientButton(
                label: _audioOnly ? tr('live.startAudio') : tr('live.startLive'),
                icon: Icons.sensors_rounded,
                loading: _starting,
                height: 54,
                onTap: _starting ? null : _start,
              ),
            ),
            if (_permError != null) ...[
              const SizedBox(height: 12),
              FadeSlideIn(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
                  decoration: BoxDecoration(color: AppColors.rose.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.rose.withValues(alpha: 0.35))),
                  child: Row(
                    children: [
                      const Icon(Icons.no_photography_outlined, size: 17, color: AppColors.rose),
                      const SizedBox(width: 9),
                      Expanded(child: Text(_permError!, style: ts(12, FontWeight.w600, AppColors.rose, height: 1.4))),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 10),
            Center(child: Text('Be kind and follow community rules while live.', style: ts(11.5, FontWeight.w500, AppColors.textMuted))),
          ],
        ),
      ),
    );
  }

  Widget _stepHeader(int n, String label) {
    return Row(
      children: [
        Container(
          width: 24,
          height: 24,
          decoration: const BoxDecoration(gradient: AppColors.primaryGradient, shape: BoxShape.circle),
          alignment: Alignment.center,
          child: Text('$n', style: ts(12, FontWeight.w900, Colors.white)),
        ),
        const SizedBox(width: 9),
        Text(label, style: ts(15, FontWeight.w900, AppColors.textPrimary)),
      ],
    );
  }

  /// Text-only preset chip for the live goal picker (same look
  /// as the category chips in Step 2).
  Widget _goalChip(String label, bool sel, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Pressable(
        onTap: onTap,
        child: AnimatedContainer(
          duration: AppMotion.fast,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: sel ? AppColors.primarySoft : AppColors.surfaceAlt,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: sel ? AppColors.primary : Colors.transparent, width: 1.4),
          ),
          child: Text(label, style: ts(12.5, FontWeight.w800, sel ? AppColors.primaryText : AppColors.textSecondary)),
        ),
      ),
    );
  }

  Widget _choiceChip(IconData icon, String label, bool active, VoidCallback onTap) {
    return Pressable(
      onTap: onTap,
      child: AnimatedContainer(
        duration: AppMotion.fast,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: active ? AppColors.primarySoft : AppColors.surfaceAlt,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: active ? AppColors.primary : Colors.transparent, width: 1.4),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 16, color: active ? AppColors.primaryText : AppColors.textMuted),
            const SizedBox(width: 7),
            Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12.5, FontWeight.w800, active ? AppColors.primaryText : AppColors.textSecondary))),
          ],
        ),
      ),
    );
  }

  Widget _modeCard(IconData icon, String title, String subtitle, bool active, VoidCallback onTap) {
    return Pressable(
      onTap: onTap,
      child: AnimatedContainer(
        duration: AppMotion.fast,
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
        decoration: BoxDecoration(
          gradient: active ? AppColors.primaryGradient : null,
          color: active ? null : AppColors.surfaceAlt,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            Icon(icon, size: 21, color: active ? Colors.white : AppColors.textMuted),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: ts(13.5, FontWeight.w800, active ? Colors.white : AppColors.textPrimary)),
                  Text(subtitle, style: ts(10.5, FontWeight.w600, active ? Colors.white.withValues(alpha: 0.8) : AppColors.textMuted), maxLines: 1, overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
