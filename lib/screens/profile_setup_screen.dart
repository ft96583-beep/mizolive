import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../services/local_files.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import 'crop_photo_screen.dart';

/// Profile setup (Batch 5 — Boss: after email verification, BEFORE
/// the category page, a page must come with a photo-upload option,
/// age via drop-down menu, and a male/female option).
///
///   Register → OTP → THIS page → categories → Home.
///
/// The photo is OPTIONAL. Date of birth (day / month / year
/// dropdowns — the day list adapts to the month and year, leap
/// years included) and gender are required. Only 15+ may enter:
/// under 15 the page shows the age message and blocks Continue.
/// The photo is cropped IN-APP (see CropPhotoScreen) so the app
/// cannot crash the way the old external cropper did.
class ProfileSetupScreen extends StatefulWidget {
  final VoidCallback onDone;
  const ProfileSetupScreen({super.key, required this.onDone});

  @override
  State<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends State<ProfileSetupScreen> {
  int? _day;
  int? _month;
  int? _year;
  String? _gender;
  String? _error;
  bool _saving = false;

  static const _months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  static bool _isLeap(int year) => year % 4 == 0 && (year % 100 != 0 || year % 400 == 0);

  static int _daysInMonth(int year, int month) {
    return switch (month) {
      2 => _isLeap(year) ? 29 : 28,
      4 || 6 || 9 || 11 => 30,
      _ => 31,
    };
  }

  int? get _ageYears {
    if (_day == null || _month == null || _year == null) return null;
    final now = DateTime.now();
    var age = now.year - _year!;
    if (now.month < _month! || (now.month == _month! && now.day < _day!)) age--;
    return age;
  }

  List<int> get _dayOptions {
    final max = _daysInMonth(_year ?? DateTime.now().year, _month ?? 1);
    return List<int>.generate(max, (i) => i + 1);
  }

  void _onMonthYearChanged() {
    // A 31st picked in January is not a valid February day — clamp
    // down instead of leaving an impossible date selected.
    final max = _daysInMonth(_year ?? DateTime.now().year, _month ?? 1);
    if (_day != null && _day! > max) setState(() => _day = max);
  }

  Future<void> _pickPhoto() async {
    try {
      final picked = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1024, maxHeight: 1024, imageQuality: 88);
      if (picked == null || !mounted) return;
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      final stored = await CropPhotoScreen.show(context, imageBytes: bytes, fileName: LocalFiles.avatarFileName());
      if (stored == null || !mounted) return;
      await AppState.instance.setAvatar(stored);
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) showAppSnack(context, 'Could not update the photo. Please allow photo access and try again.');
    }
  }

  void _continue() {
    if (_day == null || _month == null || _year == null) {
      setState(() => _error = 'Please pick your date of birth.');
      return;
    }
    final age = _ageYears!;
    if (age < 15) {
      setState(() => _error = 'You are under 15 — Mizo Live needs you to be 15 or older to join.');
      return;
    }
    if (_gender == null) {
      setState(() => _error = 'Please pick your gender.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final s = AppState.instance;
    s.setDateOfBirth(DateTime(_year!, _month!, _day!));
    s.updateProfile(s.userName, s.userHandle, gender: _gender);
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance;
    final nowYear = DateTime.now().year;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text('Set up your profile', style: ts(18, FontWeight.w900, AppColors.textPrimary)),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 30),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Almost done — a photo, your birthday and your gender. Your photo is optional; the rest helps keep Mizo Live 15+.',
              style: ts(13.5, FontWeight.w500, AppColors.textSecondary, height: 1.5),
            ),
            const SizedBox(height: 20),
            // ---- Photo (optional) ----
            Center(
              child: Pressable(
                onTap: _pickPhoto,
                child: Stack(
                  children: [
                    Container(
                      decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: AppShadows.card),
                      child: UserAvatar(size: 96, key: ValueKey('setup-avatar-${s.avatarPath}')),
                    ),
                    Positioned(
                      bottom: 0,
                      right: 0,
                      child: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(color: AppColors.primary, shape: BoxShape.circle, border: Border.all(color: AppColors.surface, width: 2)),
                        child: const Icon(Icons.camera_alt, size: 16, color: Colors.white),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Center(child: Text('Add your photo (optional)', style: ts(12.5, FontWeight.w700, AppColors.textMuted))),
            const SizedBox(height: 22),
            // ---- Date of birth ----
            const SectionHeader(title: 'Date of birth'),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<int>(
                    value: _day,
                    decoration: const InputDecoration(labelText: 'Day'),
                    items: _dayOptions.map((d) => DropdownMenuItem<int>(value: d, child: Text('$d'))).toList(),
                    onChanged: (v) => setState(() { _day = v; _error = null; }),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: DropdownButtonFormField<int>(
                    value: _month,
                    decoration: const InputDecoration(labelText: 'Month'),
                    items: List<DropdownMenuItem<int>>.generate(12, (i) => DropdownMenuItem<int>(value: i + 1, child: Text(_months[i]))),
                    onChanged: (v) {
                      setState(() { _month = v; _error = null; });
                      _onMonthYearChanged();
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: DropdownButtonFormField<int>(
                    value: _year,
                    decoration: const InputDecoration(labelText: 'Year'),
                    items: List<DropdownMenuItem<int>>.generate(nowYear - 1890 + 1, (i) => DropdownMenuItem<int>(value: nowYear - i, child: Text('${nowYear - i}'))),
                    onChanged: (v) {
                      setState(() { _year = v; _error = null; });
                      _onMonthYearChanged();
                    },
                  ),
                ),
              ],
            ),
            if (_ageYears != null) ...[
              const SizedBox(height: 8),
              Text('Age: ${_ageYears!} years', style: ts(12.5, FontWeight.w700, _ageYears! >= 15 ? AppColors.pakGreen : AppColors.rose)),
            ],
            const SizedBox(height: 22),
            // ---- Gender ----
            const SectionHeader(title: 'Gender'),
            const SizedBox(height: 10),
            Row(
              children: [
                for (final g in const ['Male', 'Female', 'Other'])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Pressable(
                      onTap: () => setState(() { _gender = g; _error = null; }),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        decoration: BoxDecoration(
                          color: _gender == g ? AppColors.primary : AppColors.surface,
                          border: Border.all(color: _gender == g ? AppColors.primary : AppColors.border),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(g, style: ts(13.5, FontWeight.w800, _gender == g ? Colors.white : AppColors.textSecondary)),
                      ),
                    ),
                  ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 16),
              Row(
                children: [
                  const Icon(Icons.error_outline, size: 16, color: AppColors.rose),
                  const SizedBox(width: 7),
                  Expanded(child: Text(_error!, style: ts(13, FontWeight.w600, AppColors.rose, height: 1.4))),
                ],
              ),
            ],
            const SizedBox(height: 24),
            GradientButton(label: 'Continue', loading: _saving, onTap: _saving ? null : _continue),
          ],
        ),
      ),
    );
  }
}
