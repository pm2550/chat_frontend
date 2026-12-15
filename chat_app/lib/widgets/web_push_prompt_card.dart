import 'package:flutter/material.dart';

import '../constants/app_colors.dart';
import '../design/design.dart';
import '../services/web_push_service.dart';

/// 会话列表顶部的"开启消息通知"提醒卡。
///
/// 网页版登录后，还没开通知的浏览器会看到它：点"开启通知"才弹浏览器的权限框
/// （浏览器要求权限框必须由用户点击触发）。iPhone 直接用浏览器打开时改为教用户
/// 添加到主屏幕；权限被拒绝过时教用户去哪里放开。不需要提醒时不占任何位置。
class WebPushPromptCard extends StatefulWidget {
  const WebPushPromptCard({
    super.key,
    WebPushService? service,
    this.padding = const EdgeInsets.fromLTRB(
        PMSpacing.l, 0, PMSpacing.l, PMSpacing.m),
  }) : _service = service;

  final WebPushService? _service;
  final EdgeInsets padding;

  @override
  State<WebPushPromptCard> createState() => _WebPushPromptCardState();
}

class _WebPushPromptCardState extends State<WebPushPromptCard> {
  late final WebPushService _service =
      widget._service ?? WebPushService.shared;
  WebPushPrompt _prompt = WebPushPrompt.none;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    // 在别处（设置页、"桌面消息通知"）开了或关了通知，这里跟着刷新。
    WebPushService.changes.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    WebPushService.changes.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    WebPushPrompt prompt;
    try {
      prompt = await _service.promptToShow();
    } catch (_) {
      prompt = WebPushPrompt.none;
    }
    if (mounted) setState(() => _prompt = prompt);
  }

  Future<void> _enable() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    String? error;
    try {
      final result = await _service.enable();
      if (!result.success) error = result.message;
    } catch (_) {
      error = '开启失败，请稍后再试。';
    }
    WebPushPrompt next;
    try {
      // 开好了就不再需要提醒；被拒绝了会变成"去设置里放开"的说明。
      next = await _service.promptToShow();
    } catch (_) {
      next = WebPushPrompt.none;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _prompt = next;
      _error = next == WebPushPrompt.enable ? error : null;
    });
  }

  Future<void> _later() async {
    setState(() {
      _prompt = WebPushPrompt.none;
      _busy = false;
      _error = null;
    });
    try {
      await _service.snoozePrompt();
    } catch (_) {
      // 记不下来也没关系，最多下次打开再提醒一次。
    }
  }

  @override
  Widget build(BuildContext context) {
    final content = switch (_prompt) {
      WebPushPrompt.none => null,
      WebPushPrompt.enable => _buildEnable(),
      WebPushPrompt.addToHomeScreen => _buildAddToHomeScreen(),
      WebPushPrompt.blocked => _buildBlocked(),
    };
    if (content == null) return const SizedBox.shrink();
    return Padding(
      padding: widget.padding,
      child: PMCard(
        elevated: false,
        background: AppColors.pixelBlue,
        padding: const EdgeInsets.all(PMSpacing.m),
        child: content,
      ),
    );
  }

  Widget _buildEnable() {
    final error = _error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _PromptHeader(
          icon: Icons.notifications_active_outlined,
          title: '开启消息通知',
          body: '关掉页面或切到后台时，也能第一时间收到新消息。',
        ),
        if (error != null) ...[
          const SizedBox(height: PMSpacing.s),
          Text(error,
              style: const TextStyle(fontSize: 12, color: AppColors.error)),
        ],
        const SizedBox(height: PMSpacing.s),
        _PromptActions(children: [
          // 浏览器的权限框可能一直没人回答（被静音成地址栏里的小图标时就是这样），
          // 所以等待期间也要能把卡片收起来。
          PMButton(
            label: '以后再说',
            variant: PMButtonVariant.link,
            compact: true,
            onPressed: _later,
          ),
          PMButton(
            label: '开启通知',
            compact: true,
            loading: _busy,
            onPressed: _enable,
          ),
        ]),
      ],
    );
  }

  Widget _buildAddToHomeScreen() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _PromptHeader(
          icon: Icons.add_to_home_screen_outlined,
          title: '添加到主屏幕，才能收到消息通知',
          body: 'iPhone / iPad 需要 iOS 16.4 及以上，两步就好：',
        ),
        const SizedBox(height: PMSpacing.s),
        const _PromptStep(
          number: 1,
          icon: Icons.ios_share,
          text: '用 Safari 打开，点底部的"分享"按钮',
        ),
        const SizedBox(height: PMSpacing.xs),
        const _PromptStep(
          number: 2,
          icon: Icons.add_box_outlined,
          text: '选"添加到主屏幕"，再从主屏幕图标打开',
        ),
        const SizedBox(height: PMSpacing.s),
        _PromptActions(children: [
          PMButton(
            label: '知道了',
            variant: PMButtonVariant.link,
            compact: true,
            onPressed: _later,
          ),
        ]),
      ],
    );
  }

  Widget _buildBlocked() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _PromptHeader(
          icon: Icons.notifications_off_outlined,
          title: '消息通知被浏览器拦住了',
          body: '之前拒绝过通知权限，这里没法再次询问。请点地址栏左侧的网站设置图标，'
              '把"通知"改为允许；手机上到系统设置 → 通知里打开 PM chat。',
        ),
        const SizedBox(height: PMSpacing.s),
        _PromptActions(children: [
          PMButton(
            label: '知道了',
            variant: PMButtonVariant.link,
            compact: true,
            onPressed: _later,
          ),
        ]),
      ],
    );
  }
}

class _PromptHeader extends StatelessWidget {
  const _PromptHeader({
    required this.icon,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 22, color: AppColors.primary),
        const SizedBox(width: PMSpacing.s),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                body,
                style: const TextStyle(
                  fontSize: 13,
                  height: 1.4,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PromptStep extends StatelessWidget {
  const _PromptStep({
    required this.number,
    required this.icon,
    required this.text,
  });

  final int number;
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const SizedBox(width: 30),
        Text(
          '$number',
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: AppColors.primary,
          ),
        ),
        const SizedBox(width: PMSpacing.s),
        Icon(icon, size: 18, color: AppColors.primary),
        const SizedBox(width: PMSpacing.s),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              fontSize: 13,
              height: 1.4,
              color: AppColors.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}

class _PromptActions extends StatelessWidget {
  const _PromptActions({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerRight,
      child: Wrap(
        spacing: PMSpacing.xs,
        runSpacing: PMSpacing.xs,
        alignment: WrapAlignment.end,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: children,
      ),
    );
  }
}
