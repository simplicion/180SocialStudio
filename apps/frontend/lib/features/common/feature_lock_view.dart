import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/app_config.dart';
import '../../core/payment/pay_bottom_sheet.dart';
import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../auth/auth_provider.dart';
import '../auth/auth_repository.dart';

/// Shown when the creator needs to recharge custom days or unlock the monthly plan.
/// Opens the 180 Pay checkout directly in-app via PayBottomSheet and verifies
/// settlement with the backend so access unlocks immediately on payment & app launch.
class FeatureLockView extends ConsumerStatefulWidget {
  const FeatureLockView({super.key});

  static (String, String) copyFor(LockReason? reason) => switch (reason) {
        LockReason.subscriptionExpired => (
            '3-Day Free Trial Expired',
            'Slide to choose custom days or drag to 28-30 days for the \$20/month plan.'
          ),
        LockReason.companySuspended => (
            'Workspace Suspended',
            'This workspace has been suspended. Contact 180 Workspace support to restore access.'
          ),
        LockReason.adminDisabled => (
            'Temporarily Unavailable',
            '180 Social Studio has been disabled by the platform administrator. Please check back later.'
          ),
        _ => (
            'Unlock 180 Social Studio',
            'Choose custom days or slide all the way to 30 days for \$20/month.'
          ),
      };

  @override
  ConsumerState<FeatureLockView> createState() => _FeatureLockViewState();
}

class _FeatureLockViewState extends ConsumerState<FeatureLockView> {
  int _selectedDays = 7;
  bool _isLoadingCheckout = false;

  bool get _isMonthlyTier => _selectedDays >= 28;

  double _calculateRechargeAmount(int days) {
    if (days >= 28) return 20.0;
    return ((days * 20.0 / 28.0) * 100).round() / 100.0;
  }

  Future<void> _handleCheckout() async {
    final isMonthly = _isMonthlyTier;
    final type = isMonthly ? 'monthly' : 'recharge';
    final days = isMonthly ? 30 : _selectedDays;

    setState(() {
      _isLoadingCheckout = true;
    });

    try {
      final api = ref.read(socialApiProvider);
      final checkout = await api.createBillingCheckout(
        type: type,
        days: days,
        returnUrl: AppConfig.oauthRedirectUri,
      );

      final uri = Uri.parse(checkout.checkoutUrl);

      if (!mounted) return;

      // Open in-app 180 Pay bottom sheet directly (Web in-DOM or Mobile in-app WebView)
      final paid = await PayBottomSheet.show(
        context,
        checkoutUrl: uri,
        returnUrl: AppConfig.oauthRedirectUri,
      );

      // Verify 180 Pay session settlement (with brief retry for async payment capture)
      final sid = checkout.sessionId;
      var verifiedPaid = paid;
      if (sid != null && sid.isNotEmpty) {
        for (var attempt = 0; attempt < 2; attempt++) {
          try {
            final res = await api.verifyBillingSession(sid);
            if (res['settled'] == true) {
              verifiedPaid = true;
              break;
            }
          } catch (_) {}
          if (attempt == 0) {
            await Future<void>.delayed(const Duration(milliseconds: 1200));
          }
        }
      }

      if (verifiedPaid) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text('Payment successful. Creator access unlocked.'),
              backgroundColor: AppTheme.success,
              duration: const Duration(seconds: 4),
            ),
          );
        }
      }
      await ref.read(sessionProvider.notifier).refreshEntitlement();
    } catch (e) {
      // Graceful fallback to external application browser if in-app bottom sheet fails
      try {
        final api = ref.read(socialApiProvider);
        final checkout = await api.createBillingCheckout(
          type: type,
          days: days,
          returnUrl: AppConfig.oauthRedirectUri,
        );
        final uri = Uri.parse(checkout.checkoutUrl);
        if (await canLaunchUrl(uri)) {
          await launchUrl(uri, mode: LaunchMode.externalApplication);
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: const Text('Payment page opened. Pull down to refresh after completing payment.'),
                backgroundColor: AppTheme.primary,
                duration: const Duration(seconds: 5),
              ),
            );
          }
        }
      } catch (fallbackErr) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Could not start checkout: $e'),
              backgroundColor: AppTheme.error,
            ),
          );
        }
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingCheckout = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider).valueOrNull;
    final ent = session?.entitlement;
    final billing = ent?.creatorBilling;
    final (defaultTitle, defaultBody) = FeatureLockView.copyFor(ent?.lockReason);

    final title = billing?.isTrial == true && billing?.trialDaysRemaining != 0
        ? '3-Day Free Trial'
        : defaultTitle;
    final body = ent?.message ?? defaultBody;

    final rechargeCost = _calculateRechargeAmount(_selectedDays);

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: SafeArea(
        child: Column(
          children: [
            // Top Header: Sign out action
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton.icon(
                    onPressed: () => ref.read(sessionProvider.notifier).logout(),
                    icon: Icon(Icons.logout_rounded, size: 16, color: AppTheme.textMuted),
                    label: Text(
                      'Sign out',
                      style: TextStyle(
                        color: AppTheme.textMuted,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () => ref.read(sessionProvider.notifier).refreshEntitlement(),
                color: AppTheme.primary,
                backgroundColor: AppTheme.surfaceElevated,
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Top Brand Logo Icon & Badge
                Center(
                  child: Container(
                    width: 76,
                    height: 76,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppTheme.surfaceElevated,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: AppTheme.primary.withValues(alpha: 0.35),
                        width: 1.5,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: AppTheme.primary.withValues(alpha: 0.25),
                          blurRadius: 24,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Image.asset(
                      'assets/logo/brand_favicon.png',
                      fit: BoxFit.contain,
                      errorBuilder: (context, error, stackTrace) => const Icon(
                        Icons.workspace_premium_rounded,
                        size: 36,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Creator Header
                Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppTheme.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AppTheme.primary.withValues(alpha: 0.3)),
                    ),
                    child: Text(
                      '180 SOCIAL STUDIO CREATOR',
                      style: TextStyle(
                        color: AppTheme.primary,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.2,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                // Title & Description
                Text(
                  title,
                  key: const Key('lock.title'),
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppTheme.textPrimary,
                      ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  body,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: AppTheme.textSecondary,
                        height: 1.4,
                      ),
                  textAlign: TextAlign.center,
                ),

                if (session != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    session.user.email,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: AppTheme.textMuted,
                        ),
                    textAlign: TextAlign.center,
                  ),
                ],

                const SizedBox(height: 18),

                // Single Unified Recharge & Monthly Slider Card
                _buildUnifiedPlanCard(rechargeCost),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    ],
  ),
),
);
  }

  Widget _buildUnifiedPlanCard(double rechargeCost) {
    final isMonthly = _isMonthlyTier;
    final activeColor = isMonthly ? AppTheme.primary : AppTheme.accent;
    final priceLabel = isMonthly ? '\$20.00 / mo' : '\$${rechargeCost.toStringAsFixed(2)}';
    final slideLabel = isMonthly
        ? 'Slide for Monthly — \$20/mo'
        : 'Slide to Pay — \$${rechargeCost.toStringAsFixed(2)}';

    return AnimatedContainer(
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      key: const ValueKey('unified_recharge_card'),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: activeColor.withValues(alpha: 0.7), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: activeColor.withValues(alpha: 0.12),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: activeColor.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: activeColor.withValues(alpha: 0.45)),
                  ),
                  child: Text(
                    isMonthly ? 'MONTHLY PLAN' : 'PAY AS YOU GO',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: activeColor,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  isMonthly ? '30 Days Full Access' : '~ \$0.71 / day',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: activeColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            isMonthly ? 'Monthly Creator Plan' : 'Recharge & Use Pass',
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.bold,
              color: AppTheme.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            isMonthly
                ? 'Full unlimited studio access unlocked at \$20.00 per month.'
                : 'Choose custom days below, or slide up to 28-30 days for the \$20/month plan.',
            style: TextStyle(fontSize: 13, color: AppTheme.textSecondary, height: 1.35),
          ),
          const SizedBox(height: 14),

          // Days Slider (1 to 30 days)
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: activeColor,
              inactiveTrackColor: AppTheme.border,
              thumbColor: Colors.white,
              overlayColor: activeColor.withValues(alpha: 0.22),
              trackHeight: 7,
              thumbShape: _GlowingSliderThumbShape(ringColor: activeColor),
            ),
            child: Slider(
              key: const Key('lock.daysSlider'),
              value: _selectedDays.toDouble(),
              min: 1,
              max: 30,
              divisions: 29,
              onChanged: (val) {
                setState(() {
                  _selectedDays = val.round();
                });
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(
                    '1 Day (\$0.71)',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: AppTheme.textMuted),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    '30 Days (\$20/mo)',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: TextStyle(fontSize: 11, color: AppTheme.textMuted),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Summary Box (shows selected days OR automatic Monthly Plan at 28-30 days)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: AppTheme.surfaceElevated,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: activeColor.withValues(alpha: 0.25)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isMonthly ? 'Monthly Plan' : 'Custom Access',
                        style: TextStyle(fontSize: 12, color: AppTheme.textMuted),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        isMonthly
                            ? '30 Days Full Access'
                            : '$_selectedDays Day${_selectedDays > 1 ? 's' : ''} Access',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  priceLabel,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    color: activeColor,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          _SlideToPayButton(
            label: slideLabel,
            hint: isMonthly
                ? 'Slide handle right or tap to subscribe at \$20/month'
                : 'Slide handle right or tap to activate $_selectedDays-day pass',
            accentColor: activeColor,
            isLoading: _isLoadingCheckout,
            onSlideComplete: _handleCheckout,
          ),
          const SizedBox(height: 10),
          Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.shield_outlined, size: 12, color: AppTheme.textMuted),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    'Opens in-app 180 Pay checkout · Instant activation',
                    style: TextStyle(fontSize: 11, color: AppTheme.textMuted),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _GlowingSliderThumbShape extends SliderComponentShape {
  const _GlowingSliderThumbShape({required this.ringColor});

  final Color ringColor;

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) => const Size(24, 24);

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    final canvas = context.canvas;
    canvas.drawCircle(
      center,
      13,
      Paint()..color = ringColor.withValues(alpha: 0.22),
    );
    canvas.drawCircle(
      center,
      9.5,
      Paint()..color = ringColor,
    );
    canvas.drawCircle(
      center,
      5.5,
      Paint()..color = Colors.white,
    );
  }
}

/// Interactive "Slide to Subscribe / Recharge" slider button.
/// Supports smooth dragging with mouse or touch, progress fill, glowing handle,
/// shimmering chevrons, tap fallback, and haptic feedback.
class _SlideToPayButton extends StatefulWidget {
  const _SlideToPayButton({
    required this.label,
    required this.hint,
    required this.accentColor,
    required this.isLoading,
    required this.onSlideComplete,
  });

  final String label;
  final String hint;
  final Color accentColor;
  final bool isLoading;
  final VoidCallback onSlideComplete;

  @override
  State<_SlideToPayButton> createState() => _SlideToPayButtonState();
}

class _SlideToPayButtonState extends State<_SlideToPayButton>
    with TickerProviderStateMixin {
  late final AnimationController _animController;
  late final AnimationController _shimmerController;
  late Animation<double> _slideAnimation;
  double _dragPosition = 0.0;
  bool _isCompleted = false;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
    )..addListener(() {
        setState(() {
          _dragPosition = _slideAnimation.value;
        });
      });

    _shimmerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat();
  }

  @override
  void dispose() {
    _animController.dispose();
    _shimmerController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant _SlideToPayButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.isLoading && oldWidget.isLoading && _isCompleted) {
      _resetSlider();
    }
  }

  void _resetSlider() {
    if (mounted) {
      setState(() {
        _isCompleted = false;
        _dragPosition = 0.0;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    const double trackHeight = 52.0;
    const double knobSize = 44.0;
    const double knobMargin = 4.0;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final maxDrag = (constraints.maxWidth - knobSize - (knobMargin * 2))
                .clamp(0.0, double.infinity);
            final progress =
                maxDrag > 0 ? (_dragPosition / maxDrag).clamp(0.0, 1.0) : 0.0;

            return GestureDetector(
              onHorizontalDragUpdate: widget.isLoading || _isCompleted
                  ? null
                  : (details) {
                      if (_animController.isAnimating) _animController.stop();
                      setState(() {
                        _dragPosition =
                            (_dragPosition + details.delta.dx).clamp(0.0, maxDrag);
                      });
                    },
              onHorizontalDragEnd: widget.isLoading || _isCompleted
                  ? null
                  : (details) {
                      final currProgress =
                          maxDrag > 0 ? (_dragPosition / maxDrag) : 0.0;
                      if (currProgress >= 0.78) {
                        setState(() {
                          _dragPosition = maxDrag;
                          _isCompleted = true;
                        });
                        HapticFeedback.mediumImpact();
                        widget.onSlideComplete();
                      } else {
                        _slideAnimation = Tween<double>(
                          begin: _dragPosition,
                          end: 0.0,
                        ).animate(
                          CurvedAnimation(
                            parent: _animController,
                            curve: Curves.easeOutCubic,
                          ),
                        );
                        _animController.forward(from: 0.0);
                      }
                    },
              onTap: widget.isLoading || _isCompleted
                  ? null
                  : () {
                      _slideAnimation = Tween<double>(
                        begin: _dragPosition,
                        end: maxDrag,
                      ).animate(
                        CurvedAnimation(
                          parent: _animController,
                          curve: Curves.easeInOutCubic,
                        ),
                      );
                      _animController.forward(from: 0.0).then((_) {
                        if (mounted) {
                          setState(() {
                            _isCompleted = true;
                          });
                          HapticFeedback.mediumImpact();
                          widget.onSlideComplete();
                        }
                      });
                    },
              child: Container(
                height: trackHeight,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: Color.lerp(
                    widget.accentColor.withValues(alpha: 0.12),
                    widget.accentColor.withValues(alpha: 0.28),
                    progress,
                  ),
                  borderRadius: BorderRadius.circular(trackHeight / 2),
                  border: Border.all(
                    color: widget.accentColor
                        .withValues(alpha: 0.4 + (0.4 * progress)),
                    width: 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: widget.accentColor
                          .withValues(alpha: 0.15 + (0.2 * progress)),
                      blurRadius: 14,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Stack(
                  alignment: Alignment.centerLeft,
                  children: [
                    // Filled track behind knob
                    Positioned(
                      left: 0,
                      top: 0,
                      bottom: 0,
                      width: (knobMargin + _dragPosition + (knobSize / 2))
                          .clamp(0.0, constraints.maxWidth),
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(trackHeight / 2),
                          gradient: LinearGradient(
                            colors: [
                              widget.accentColor.withValues(alpha: 0.3),
                              widget.accentColor.withValues(alpha: 0.65),
                            ],
                          ),
                        ),
                      ),
                    ),

                    // Centered Text Label & Shimmer Chevrons
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.only(left: 54, right: 16),
                        child: AnimatedBuilder(
                          animation: _shimmerController,
                          builder: (context, child) {
                            final shimmerVal = _shimmerController.value;
                            return Opacity(
                              opacity:
                                  (1.0 - (progress * 1.6)).clamp(0.0, 1.0),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Flexible(
                                    child: Text(
                                      widget.label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.white,
                                        letterSpacing: 0.2,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: List.generate(3, (i) {
                                      final chevronOpacity =
                                          ((shimmerVal + (i * 0.25)) % 1.0);
                                      return Opacity(
                                        opacity: (0.35 + (0.65 * chevronOpacity))
                                            .clamp(0.0, 1.0),
                                        child: Icon(
                                          Icons.chevron_right_rounded,
                                          size: 16,
                                          color: widget.accentColor,
                                        ),
                                      );
                                    }),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                    ),

                    // Draggable Knob / Handle
                    Positioned(
                      left: knobMargin + _dragPosition,
                      top: knobMargin,
                      child: Container(
                        width: knobSize,
                        height: knobSize,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            colors: [
                              Color.lerp(widget.accentColor, Colors.white, 0.28)!,
                              widget.accentColor,
                            ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.45),
                            width: 1.2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: widget.accentColor.withValues(alpha: 0.55),
                              blurRadius: 12,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Center(
                          child: widget.isLoading
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.2,
                                    color: Colors.white,
                                  ),
                                )
                              : Icon(
                                  _isCompleted
                                      ? Icons.check_rounded
                                      : Icons.arrow_forward_rounded,
                                  size: 21,
                                  color: Colors.white,
                                ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),

        const SizedBox(height: 8),

        // Hint under slider
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.swipe_right_alt_rounded,
                size: 13, color: AppTheme.textMuted),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                widget.hint,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  color: AppTheme.textMuted,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
