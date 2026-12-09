import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../core/mock_data.dart';
import '../core/widgets/app_controls.dart';
import '../core/widgets/lane_divider.dart';
import '../services/api_service.dart';

class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('ADMIN CONSOLE',
                style: AppTheme.eyebrow(color: AppColors.caution)),
            const SizedBox(height: 2),
            Text('MARG', style: AppTheme.display(19, weight: FontWeight.w800)),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Sign out',
            icon: const Icon(Icons.logout, size: 20),
            onPressed: () async {
              await ApiService.signOut();
              if (!context.mounted) return;
              Navigator.pushNamedAndRemoveUntil(context, '/login', (r) => false);
            },
          ),
        ],
        bottom: TabBar(
          controller: _tabs,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          indicatorColor: AppColors.caution,
          indicatorWeight: 2.5,
          labelColor: AppColors.chalk,
          unselectedLabelColor: AppColors.muted,
          labelStyle: AppTheme.body(13.5, weight: FontWeight.w600),
          tabs: const [
            Tab(text: 'Overview'),
            Tab(text: 'Users'),
            Tab(text: 'SOS'),
            Tab(text: 'Hazards'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: const [
          _OverviewTab(),
          _UsersTab(),
          _SosTab(),
          _HazardsTab(),
        ],
      ),
    );
  }
}

// ============================================================== OVERVIEW

class _OverviewTab extends StatefulWidget {
  const _OverviewTab();

  @override
  State<_OverviewTab> createState() => _OverviewTabState();
}

class _OverviewTabState extends State<_OverviewTab> {
  Map<String, dynamic>? _stats;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final s = await ApiService.adminStats();
      if (!mounted) return;
      setState(() {
        _stats = s;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.message;
      });
    }
  }

  void _openBroadcast() {
    final title = TextEditingController();
    final body = TextEditingController();
    var sending = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: Container(
            padding: const EdgeInsets.fromLTRB(24, 22, 24, 32),
            decoration: const BoxDecoration(
              color: AppColors.asphalt800,
              borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Broadcast a safety notice',
                    style: AppTheme.display(20, weight: FontWeight.w700)),
                const SizedBox(height: 6),
                Text(
                  'Goes to every active user with the app installed. Use it for road closures and severe weather, not announcements.',
                  style: AppTheme.body(13, color: AppColors.muted),
                ),
                const SizedBox(height: 20),
                AppTextField(
                  label: 'Title',
                  hint: 'Heavy rain warning',
                  controller: title,
                  icon: Icons.campaign_outlined,
                ),
                const SizedBox(height: 16),
                AppTextField(
                  label: 'Message',
                  hint: 'Visibility is poor across the city. Reduce speed.',
                  controller: body,
                  icon: Icons.notes,
                ),
                const SizedBox(height: 24),
                AppButton(
                  label: 'Send to all users',
                  color: AppColors.caution,
                  loading: sending,
                  onPressed: () async {
                    if (title.text.trim().isEmpty || body.text.trim().isEmpty) {
                      return;
                    }
                    setSheet(() => sending = true);
                    try {
                      final res = await ApiService.adminBroadcast(
                        title: title.text.trim(),
                        body: body.text.trim(),
                      );
                      if (!ctx.mounted) return;
                      Navigator.pop(ctx);
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                            content: Text(
                                'Delivered to ${res['delivered']} of ${res['recipients']} devices')),
                      );
                    } on ApiException catch (e) {
                      setSheet(() => sending = false);
                      if (!ctx.mounted) return;
                      ScaffoldMessenger.of(ctx)
                          .showSnackBar(SnackBar(content: Text(e.message)));
                    }
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(
          child:
          CircularProgressIndicator(color: AppColors.safe, strokeWidth: 2.5));
    }

    if (_error != null) {
      return _ErrorState(message: _error!, onRetry: _load);
    }

    final s = _stats!;
    final users = s['users'] as Map;
    final sos = s['sos'] as Map;
    final hazards = s['hazards'] as Map;
    final journeys = s['journeys'] as Map;

    return RefreshIndicator(
      onRefresh: _load,
      color: AppColors.safe,
      backgroundColor: AppColors.asphalt800,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
        children: [
          // Active SOS is the one number that needs acting on, so it gets
          // its own card rather than sitting in a grid of equals.
          if ((sos['active'] as int) > 0)
            Container(
              padding: const EdgeInsets.all(18),
              margin: const EdgeInsets.only(bottom: 20),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.danger),
                color: AppColors.danger.withValues(alpha: 0.12),
              ),
              child: Row(
                children: [
                  const Icon(Icons.emergency, color: AppColors.danger, size: 30),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${sos['active']} active SOS alert${sos['active'] == 1 ? '' : 's'}',
                            style: AppTheme.display(18,
                                weight: FontWeight.w700,
                                color: AppColors.danger)),
                        const SizedBox(height: 3),
                        Text('Someone is waiting on help right now.',
                            style:
                            AppTheme.body(13, color: AppColors.muted)),
                      ],
                    ),
                  ),
                ],
              ),
            ),

          const SectionHeader('Users'),
          Row(
            children: [
              _StatCard(
                  label: 'Total',
                  value: '${users['total']}',
                  icon: Icons.people_outline),
              const SizedBox(width: 12),
              _StatCard(
                  label: 'New this week',
                  value: '${users['new_this_week']}',
                  icon: Icons.person_add_outlined,
                  color: AppColors.safe),
              const SizedBox(width: 12),
              _StatCard(
                  label: 'Blocked',
                  value: '${users['blocked']}',
                  icon: Icons.block,
                  color: (users['blocked'] as int) > 0
                      ? AppColors.danger
                      : AppColors.muted),
            ],
          ),
          const SizedBox(height: 24),

          const SectionHeader('SOS alerts'),
          Row(
            children: [
              _StatCard(
                  label: 'Active',
                  value: '${sos['active']}',
                  icon: Icons.emergency_outlined,
                  color: (sos['active'] as int) > 0
                      ? AppColors.danger
                      : AppColors.safe),
              const SizedBox(width: 12),
              _StatCard(
                  label: 'Last 24h',
                  value: '${sos['today']}',
                  icon: Icons.schedule,
                  color: AppColors.caution),
              const SizedBox(width: 12),
              _StatCard(
                  label: 'All time',
                  value: '${sos['total']}',
                  icon: Icons.history),
            ],
          ),
          const SizedBox(height: 24),

          const SectionHeader('Hazards'),
          Row(
            children: [
              _StatCard(
                  label: 'Active',
                  value: '${hazards['active']}',
                  icon: Icons.warning_amber_rounded,
                  color: AppColors.caution),
              const SizedBox(width: 12),
              _StatCard(
                  label: 'Last 24h',
                  value: '${hazards['today']}',
                  icon: Icons.today),
              const SizedBox(width: 12),
              _StatCard(
                  label: 'All time',
                  value: '${hazards['total']}',
                  icon: Icons.summarize_outlined),
            ],
          ),
          const SizedBox(height: 24),

          const SectionHeader('Journeys'),
          Row(
            children: [
              _StatCard(
                  label: 'In progress',
                  value: '${journeys['in_progress']}',
                  icon: Icons.navigation_outlined,
                  color: AppColors.safe),
              const SizedBox(width: 12),
              _StatCard(
                  label: 'This week',
                  value: '${journeys['this_week']}',
                  icon: Icons.date_range),
              const SizedBox(width: 12),
              _StatCard(
                  label: 'All time',
                  value: '${journeys['total']}',
                  icon: Icons.route_outlined),
            ],
          ),
          const SizedBox(height: 30),

          AppButton(
            label: 'Broadcast a notice',
            icon: Icons.campaign_outlined,
            color: AppColors.caution,
            outlined: true,
            onPressed: _openBroadcast,
          ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label, value;
  final IconData icon;
  final Color color;

  const _StatCard({
    required this.label,
    required this.value,
    required this.icon,
    this.color = AppColors.chalk,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: AppTheme.panel(radius: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(height: 12),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(value, style: AppTheme.data(24, color: color)),
            ),
            const SizedBox(height: 4),
            Text(label.toUpperCase(),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.eyebrow()),
          ],
        ),
      ),
    );
  }
}

// ================================================================= USERS

class _UsersTab extends StatefulWidget {
  const _UsersTab();

  @override
  State<_UsersTab> createState() => _UsersTabState();
}

class _UsersTabState extends State<_UsersTab> {
  final _search = TextEditingController();
  List<Map<String, dynamic>> _users = [];
  String _filter = 'all';
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await ApiService.adminUsers(
        query: _search.text.trim(),
        status: _filter,
      );
      if (!mounted) return;
      setState(() {
        _users = list;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.message;
      });
    }
  }

  Future<void> _confirmBlock(Map<String, dynamic> user) async {
    final reason = TextEditingController();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.asphalt800,
        shape:
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Block ${user['name']}?',
            style: AppTheme.display(18, weight: FontWeight.w700)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'They will be signed out immediately and cannot use MARG until unblocked. Their SOS alerts will stop working.',
              style: AppTheme.body(13.5, color: AppColors.muted),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: reason,
              style: AppTheme.body(14),
              cursorColor: AppColors.safe,
              decoration: InputDecoration(
                hintText: 'Reason (shown to the user)',
                hintStyle: AppTheme.body(13.5, color: AppColors.faint),
                filled: true,
                fillColor: AppColors.asphalt700,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Cancel',
                style: AppTheme.body(14, color: AppColors.muted)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Block',
                style: AppTheme.body(14,
                    color: AppColors.danger, weight: FontWeight.w700)),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      await ApiService.adminBlockUser(
        user['id'] as int,
        reason.text.trim().isEmpty
            ? 'Account suspended by an administrator.'
            : reason.text.trim(),
      );
      _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _unblock(Map<String, dynamic> user) async {
    try {
      await ApiService.adminUnblockUser(user['id'] as int);
      _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  void _showDetail(Map<String, dynamic> u) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.fromLTRB(24, 22, 24, 32),
        decoration: const BoxDecoration(
          color: AppColors.asphalt800,
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: AppColors.asphalt600,
                  child: Text((u['name'] as String)[0].toUpperCase(),
                      style: AppTheme.display(18, weight: FontWeight.w700)),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(u['name'] as String,
                          style:
                          AppTheme.display(19, weight: FontWeight.w700)),
                      Text(u['email'] as String,
                          style:
                          AppTheme.body(13, color: AppColors.muted)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            const LaneDivider(dashWidth: 8, gap: 6),
            const SizedBox(height: 16),
            _kv('Phone', u['phone']),
            _kv('Blood group', u['blood_group']),
            _kv('Vehicle', '${u['vehicle_type']} · ${u['vehicle_number'] ?? '—'}'),
            _kv('Guardians', '${u['guardian_count']}'),
            _kv('Hazards reported', '${u['hazard_count']}'),
            _kv('Journeys', '${u['journey_count']}'),
            _kv('SOS alerts', '${u['sos_count']}'),
            if (u['is_blocked'] == true) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(13),
                decoration: AppTheme.panel(
                    border: AppColors.danger.withValues(alpha: 0.5)),
                child: Row(
                  children: [
                    const Icon(Icons.block, size: 17, color: AppColors.danger),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Text(u['blocked_reason'] ?? 'Blocked',
                          style: AppTheme.body(12.5)),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _kv(String k, dynamic v) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      children: [
        SizedBox(
          width: 140,
          child: Text(k.toUpperCase(), style: AppTheme.eyebrow()),
        ),
        Expanded(
          child: Text('$v',
              style: AppTheme.body(13.5, weight: FontWeight.w500)),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
          child: Column(
            children: [
              TextField(
                controller: _search,
                style: AppTheme.body(14.5),
                cursorColor: AppColors.safe,
                onSubmitted: (_) => _load(),
                decoration: InputDecoration(
                  hintText: 'Search by name, email or phone',
                  hintStyle: AppTheme.body(14, color: AppColors.faint),
                  prefixIcon: const Icon(Icons.search,
                      size: 20, color: AppColors.muted),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.arrow_forward,
                        size: 18, color: AppColors.safe),
                    onPressed: _load,
                  ),
                  filled: true,
                  fillColor: AppColors.asphalt800,
                  contentPadding: const EdgeInsets.symmetric(vertical: 14),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: AppColors.asphalt600),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: AppColors.asphalt600),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  for (final f in ['all', 'active', 'blocked'])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: GestureDetector(
                        onTap: () {
                          setState(() => _filter = f);
                          _load();
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 8),
                          decoration: BoxDecoration(
                            color: _filter == f
                                ? AppColors.safe.withValues(alpha: 0.15)
                                : AppColors.asphalt800,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                                color: _filter == f
                                    ? AppColors.safe
                                    : AppColors.asphalt600),
                          ),
                          child: Text(
                            f[0].toUpperCase() + f.substring(1),
                            style: AppTheme.body(12.5,
                                weight: FontWeight.w600,
                                color: _filter == f
                                    ? AppColors.safe
                                    : AppColors.muted),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        Expanded(child: _buildList()),
      ],
    );
  }

  Widget _buildList() {
    if (_loading) {
      return const Center(
          child:
          CircularProgressIndicator(color: AppColors.safe, strokeWidth: 2.5));
    }
    if (_error != null) return _ErrorState(message: _error!, onRetry: _load);
    if (_users.isEmpty) {
      return Center(
        child: Text('No users match that search',
            style: AppTheme.body(14, color: AppColors.muted)),
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      color: AppColors.safe,
      backgroundColor: AppColors.asphalt800,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        itemCount: _users.length,
        itemBuilder: (_, i) {
          final u = _users[i];
          final blocked = u['is_blocked'] == true;
          final isAdmin = u['is_admin'] == true;

          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(14),
            decoration: AppTheme.panel(
              border: blocked
                  ? AppColors.danger.withValues(alpha: 0.4)
                  : AppColors.asphalt600,
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 20,
                      backgroundColor: blocked
                          ? AppColors.danger.withValues(alpha: 0.2)
                          : AppColors.asphalt600,
                      child: Text(
                        (u['name'] as String)[0].toUpperCase(),
                        style: AppTheme.display(15,
                            weight: FontWeight.w700,
                            color: blocked ? AppColors.danger : AppColors.chalk),
                      ),
                    ),
                    const SizedBox(width: 13),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(u['name'] as String,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTheme.body(15,
                                        weight: FontWeight.w600)),
                              ),
                              if (isAdmin) ...[
                                const SizedBox(width: 8),
                                const StatusPill(
                                    label: 'Admin', color: AppColors.caution),
                              ],
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(u['email'] as String,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style:
                              AppTheme.body(12.5, color: AppColors.muted)),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.info_outline,
                          size: 19, color: AppColors.muted),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _showDetail(u),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    _mini('${u['journey_count']}', 'trips'),
                    _mini('${u['hazard_count']}', 'reports'),
                    _mini('${u['sos_count']}', 'SOS'),
                    const Spacer(),
                    if (isAdmin)
                      Text('Protected',
                          style: AppTheme.body(12, color: AppColors.faint))
                    else if (blocked)
                      TextButton.icon(
                        onPressed: () => _unblock(u),
                        icon: const Icon(Icons.lock_open,
                            size: 16, color: AppColors.safe),
                        label: Text('Unblock',
                            style: AppTheme.body(13,
                                color: AppColors.safe,
                                weight: FontWeight.w600)),
                      )
                    else
                      TextButton.icon(
                        onPressed: () => _confirmBlock(u),
                        icon: const Icon(Icons.block,
                            size: 16, color: AppColors.danger),
                        label: Text('Block',
                            style: AppTheme.body(13,
                                color: AppColors.danger,
                                weight: FontWeight.w600)),
                      ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _mini(String value, String label) => Padding(
    padding: const EdgeInsets.only(right: 16),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text(value, style: AppTheme.data(13)),
        const SizedBox(width: 4),
        Text(label, style: AppTheme.body(11.5, color: AppColors.faint)),
      ],
    ),
  );
}

// =================================================================== SOS

class _SosTab extends StatefulWidget {
  const _SosTab();

  @override
  State<_SosTab> createState() => _SosTabState();
}

class _SosTabState extends State<_SosTab> {
  List<Map<String, dynamic>> _alerts = [];
  String _filter = 'all';
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await ApiService.adminSosAlerts(status: _filter);
      if (!mounted) return;
      setState(() {
        _alerts = list;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.message;
      });
    }
  }

  Future<void> _resolve(int id) async {
    try {
      await ApiService.adminResolveSos(id);
      _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
          child: Row(
            children: [
              for (final f in ['all', 'active', 'resolved'])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: GestureDetector(
                    onTap: () {
                      setState(() => _filter = f);
                      _load();
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        color: _filter == f
                            ? AppColors.danger.withValues(alpha: 0.15)
                            : AppColors.asphalt800,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                            color: _filter == f
                                ? AppColors.danger
                                : AppColors.asphalt600),
                      ),
                      child: Text(
                        f[0].toUpperCase() + f.substring(1),
                        style: AppTheme.body(12.5,
                            weight: FontWeight.w600,
                            color: _filter == f
                                ? AppColors.danger
                                : AppColors.muted),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Expanded(child: _buildList()),
      ],
    );
  }

  Widget _buildList() {
    if (_loading) {
      return const Center(
          child:
          CircularProgressIndicator(color: AppColors.safe, strokeWidth: 2.5));
    }
    if (_error != null) return _ErrorState(message: _error!, onRetry: _load);
    if (_alerts.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.check_circle_outline,
                size: 40, color: AppColors.safe),
            const SizedBox(height: 14),
            Text('No alerts to show',
                style: AppTheme.body(14, color: AppColors.muted)),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      color: AppColors.safe,
      backgroundColor: AppColors.asphalt800,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        itemCount: _alerts.length,
        itemBuilder: (_, i) {
          final a = _alerts[i];
          final active = a['status'] == 'active';

          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(16),
            decoration: AppTheme.panel(
              border: active
                  ? AppColors.danger
                  : AppColors.asphalt600,
            ).copyWith(
              color: active
                  ? AppColors.danger.withValues(alpha: 0.07)
                  : AppColors.asphalt800,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(active ? Icons.emergency : Icons.check_circle,
                        size: 20,
                        color: active ? AppColors.danger : AppColors.safe),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(a['user_name'] as String,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style:
                          AppTheme.display(17, weight: FontWeight.w700)),
                    ),
                    StatusPill(
                      label: active ? 'Active' : 'Resolved',
                      color: active ? AppColors.danger : AppColors.safe,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _row(Icons.place_outlined,
                    a['place_name'] ?? '${a['latitude']}, ${a['longitude']}'),
                _row(Icons.schedule, _formatTime(a['created_at'] as String)),
                if (a['user_phone'] != null)
                  _row(Icons.phone_outlined, a['user_phone'] as String),
                if (a['blood_group'] != null)
                  _row(Icons.bloodtype_outlined,
                      'Blood group ${a['blood_group']}'),
                if (a['vehicle_number'] != null)
                  _row(Icons.pin_outlined, a['vehicle_number'] as String),
                _row(Icons.notifications_active_outlined,
                    '${a['guardians_notified']} guardian(s) notified'),

                if (active) ...[
                  const SizedBox(height: 14),
                  AppButton(
                    label: 'Mark resolved',
                    color: AppColors.safe,
                    outlined: true,
                    onPressed: () => _resolve(a['id'] as int),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _row(IconData icon, String text) => Padding(
    padding: const EdgeInsets.only(bottom: 7),
    child: Row(
      children: [
        Icon(icon, size: 15, color: AppColors.muted),
        const SizedBox(width: 11),
        Expanded(
          child: Text(text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.body(13, color: AppColors.muted)),
        ),
      ],
    ),
  );

  String _formatTime(String iso) {
    final t = DateTime.tryParse(iso);
    if (t == null) return iso;
    final diff = DateTime.now().toUtc().difference(t);
    if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
    if (diff.inHours < 24) return '${diff.inHours} hr ago';
    return '${diff.inDays} d ago';
  }
}

// =============================================================== HAZARDS

class _HazardsTab extends StatefulWidget {
  const _HazardsTab();

  @override
  State<_HazardsTab> createState() => _HazardsTabState();
}

class _HazardsTabState extends State<_HazardsTab> {
  List<Map<String, dynamic>> _hazards = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await ApiService.adminHazards(status: 'active');
      if (!mounted) return;
      setState(() {
        _hazards = list;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.message;
      });
    }
  }

  Future<void> _delete(Map<String, dynamic> h) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.asphalt800,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Delete this report?',
            style: AppTheme.display(18, weight: FontWeight.w700)),
        content: Text(
          'Use this for false or malicious reports. The record is removed entirely.',
          style: AppTheme.body(13.5, color: AppColors.muted),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Cancel',
                style: AppTheme.body(14, color: AppColors.muted)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Delete',
                style: AppTheme.body(14,
                    color: AppColors.danger, weight: FontWeight.w700)),
          ),
        ],
      ),
    );

    if (ok != true) return;

    try {
      await ApiService.adminDeleteHazard(h['id'] as int);
      _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(
          child:
          CircularProgressIndicator(color: AppColors.safe, strokeWidth: 2.5));
    }
    if (_error != null) return _ErrorState(message: _error!, onRetry: _load);
    if (_hazards.isEmpty) {
      return Center(
        child: Text('No active hazard reports',
            style: AppTheme.body(14, color: AppColors.muted)),
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      color: AppColors.safe,
      backgroundColor: AppColors.asphalt800,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
        itemCount: _hazards.length,
        itemBuilder: (_, i) {
          final h = _hazards[i];
          final type = hazardTypes.firstWhere(
                (t) => t.id == h['type'],
            orElse: () => hazardTypes.first,
          );

          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(14),
            decoration: AppTheme.panel(),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: type.color.withValues(alpha: 0.13),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(type.icon, color: type.color, size: 20),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(type.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTheme.body(14.5,
                                    weight: FontWeight.w600)),
                          ),
                          const SizedBox(width: 8),
                          Text('${h['confirmations']}×',
                              style: AppTheme.data(12,
                                  color: (h['confirmations'] as int) > 2
                                      ? AppColors.safe
                                      : AppColors.muted)),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${h['reported_by']} · ${h['place_name'] ?? 'Unknown location'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.body(12, color: AppColors.muted),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline,
                      size: 19, color: AppColors.danger),
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _delete(h),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

// ================================================================ SHARED

class _ErrorState extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _ErrorState({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(40),
      children: [
        const SizedBox(height: 60),
        const Icon(Icons.cloud_off, size: 42, color: AppColors.faint),
        const SizedBox(height: 18),
        Text(message,
            textAlign: TextAlign.center,
            style: AppTheme.body(13.5, color: AppColors.muted)),
        const SizedBox(height: 24),
        AppButton(label: 'Try again', onPressed: onRetry),
      ],
    );
  }
}