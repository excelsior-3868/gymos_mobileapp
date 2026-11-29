import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../providers/gym_provider.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../../widgets/ui_components.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  Future<void> _changePhoto(BuildContext context, bool hasPhoto) async {
    final gym = Provider.of<GymProvider>(context, listen: false);
    final messenger = ScaffoldMessenger.of(context);
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(ctx, 'camera'),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.pop(ctx, 'gallery'),
            ),
            if (hasPhoto)
              ListTile(
                leading: Icon(
                  Icons.delete_outline,
                  color: AppColors.danger,
                ),
                title: Text(
                  'Remove photo',
                  style: TextStyle(color: AppColors.danger),
                ),
                onTap: () => Navigator.pop(ctx, 'remove'),
              ),
          ],
        ),
      ),
    );
    if (choice == null) return;

    try {
      if (choice == 'remove') {
        await gym.removeProfilePhoto();
        messenger.showSnackBar(
          const SnackBar(content: Text('Profile photo removed.')),
        );
        return;
      }
      final picked = await ImagePicker().pickImage(
        source: choice == 'camera' ? ImageSource.camera : ImageSource.gallery,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 85,
      );
      if (picked == null) return;

      final file = File(picked.path);
      final bytes = await file.length();
      const maxUploadBytes = 5 * 1024 * 1024;
      if (bytes > maxUploadBytes) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Please choose an image smaller than 5 MB.')),
        );
        return;
      }

      final lower = picked.path.toLowerCase();
      final String? mime = lower.endsWith('.jpg') || lower.endsWith('.jpeg')
          ? 'image/jpeg'
          : lower.endsWith('.png')
              ? 'image/png'
              : lower.endsWith('.webp')
                  ? 'image/webp'
                  : null;
      if (mime == null) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Only JPG, PNG, and WebP images are supported.')),
        );
        return;
      }

      await gym.uploadProfilePhoto(picked.path, mime: mime);
      messenger.showSnackBar(
        const SnackBar(content: Text('Profile photo updated.')),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    final gym = Provider.of<GymProvider>(context);
    final topPadding = MediaQuery.of(context).padding.top;
    final bottomPadding = MediaQuery.of(context).padding.bottom;

    if (gym.isLoadingMe && gym.me == null) {
      return Scaffold(
        backgroundColor: AppColors.bg,
        body: LoadingBlock(),
      );
    }

    if (gym.meError != null && gym.me == null) {
      return Scaffold(
        backgroundColor: AppColors.bg,
        body: ErrorStateView(
          message: gym.meError,
          onRetry: () => gym.fetchMe(),
        ),
      );
    }

    final me = gym.me;
    if (me == null) {
      return Scaffold(
        backgroundColor: AppColors.bg,
        body: LoadingBlock(),
      );
    }

    final member = me.member;

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () => gym.fetchMe(),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            16,
            topPadding + 8,
            16,
            bottomPadding + 24,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppHeader(
                title: 'Profile',
                onBack: () => Navigator.pop(context),
              ),
              const SizedBox(height: 12),

              // Profile Identity Card
              AppCard(
                child: Column(
                  children: [
                    GestureDetector(
                      onTap: () => _changePhoto(
                        context,
                        (member.photoUrl ?? '').isNotEmpty,
                      ),
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          AppAvatar(
                            name: member.fullName,
                            uri: member.photoUrl,
                            size: 96,
                            ring: true,
                          ),
                          Positioned(
                            right: 0,
                            bottom: 0,
                            child: Container(
                              width: 30,
                              height: 30,
                              decoration: BoxDecoration(
                                color: AppColors.primary,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: AppColors.surface,
                                  width: 2,
                                ),
                              ),
                              child: const Icon(
                                Icons.photo_camera,
                                size: 15,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      member.fullName,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        color: AppColors.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      member.phone,
                      style: TextStyle(
                        fontSize: 14,
                        color: AppColors.textMuted,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        AppBadge(
                          text: 'ID ${member.registrationNumber}',
                          tone: BadgeTone.info,
                          icon: Icons.badge_outlined,
                        ),
                        const SizedBox(width: 8),
                        AppBadge(
                          text: member.isActive == true ? 'Active' : 'Inactive',
                          tone: member.isActive == true
                              ? BadgeTone.success
                              : BadgeTone.danger,
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Member since ${AppFormat.formatDate(member.registrationDate)}',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Personal Details Card
              AppCard(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  children: [
                    _buildDetailRow(
                      icon: Icons.email_outlined,
                      title: 'Email',
                      subtitle: (member.email ?? '').isNotEmpty
                          ? member.email!
                          : '—',
                    ),
                    const AppDivider(),
                    _buildDetailRow(
                      icon: Icons.cake_outlined,
                      title: 'Date of birth',
                      right: AppFormat.formatDate(member.dob),
                    ),
                    const AppDivider(),
                    _buildDetailRow(
                      icon: Icons.water_drop_outlined,
                      title: 'Blood group',
                      right: member.bloodGroup ?? '—',
                    ),
                    const AppDivider(),
                    _buildDetailRow(
                      icon: Icons.location_on_outlined,
                      title: 'Address',
                      subtitle: (member.address ?? '').isNotEmpty
                          ? member.address!
                          : '—',
                    ),
                    const AppDivider(),
                    _buildDetailRow(
                      icon: Icons.contact_phone_outlined,
                      title: 'Emergency contact',
                      subtitle: (member.emergencyContact ?? '').isNotEmpty
                          ? member.emergencyContact!
                          : '—',
                    ),
                    if ((member.healthConditions ?? '').isNotEmpty) ...[
                      const AppDivider(),
                      _buildDetailRow(
                        icon: Icons.health_and_safety_outlined,
                        title: 'Health conditions',
                        subtitle: member.healthConditions!,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDetailRow({
    required IconData icon,
    required String title,
    String? subtitle,
    String? right,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          IconBubble(name: icon, size: 38),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AppColors.text,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textMuted,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
          if (right != null) ...[
            const SizedBox(width: 8),
            Text(
              right,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppColors.text,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
