import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:virundhu/screens/core/profile_page.dart';
import 'package:virundhu/services/booking_service.dart';
import 'package:virundhu/services/menu_service.dart';
import 'package:virundhu/services/order_service.dart';

class AdminDashboardPage extends StatefulWidget {
  final bool showAppBar;

  const AdminDashboardPage({super.key, this.showAppBar = true});

  @override
  State<AdminDashboardPage> createState() => _AdminDashboardPageState();
}

class _AdminDashboardPageState extends State<AdminDashboardPage>
    with TickerProviderStateMixin {
  late Future<_AdminDashboardData> _dashboardFuture;
  late final RealtimeChannel _dashboardChannel;
  late final AnimationController _fadeController;
  late final AnimationController _pulseController;
  late final AnimationController _staggerController;

  @override
  void initState() {
    super.initState();

    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    )..forward();

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 1),
    )..repeat(reverse: true);

    _staggerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..forward();

    _dashboardFuture = _loadDashboard();
    _dashboardChannel = Supabase.instance.client
        .channel('admin-dashboard-live')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'orders',
          callback: (_) {
            if (mounted) _refresh();
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'table_bookings',
          callback: (_) {
            if (mounted) _refresh();
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'menu_items',
          callback: (_) {
            if (mounted) _refresh();
          },
        )
        .subscribe();
  }

  @override
  void dispose() {
    Supabase.instance.client.removeChannel(_dashboardChannel);
    _fadeController.dispose();
    _pulseController.dispose();
    _staggerController.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    final future = _loadDashboard();
    setState(() {
      _dashboardFuture = future;
    });
    _staggerController.reset();
    _staggerController.forward();
    await future;
  }

  Future<_AdminDashboardData> _loadDashboard() async {
    final results = await Future.wait<dynamic>([
      OrderService.fetchAllOrders(),
      BookingService.fetchAllBookings(),
      MenuService.fetchAllMenuAdmin(),
    ]);

    final orders = List<Map<String, dynamic>>.from(results[0] as List);
    final bookings = List<Map<String, dynamic>>.from(results[1] as List);
    final menuItems = List<Map<String, dynamic>>.from(results[2] as List);
    final now = DateTime.now();

    final todayOrders = orders.where((o) => _isSameDay(_safeDate(o['date']), now)).toList();
    final pendingOrders = orders.where((o) {
      final s = _display(o['status']).toLowerCase();
      return s == 'placed' || s == 'accepted' || s == 'preparing' || s == 'out for delivery';
    }).toList();

    final todayBookings = bookings.where((b) {
      final parsed = DateTime.tryParse(b['date']?.toString() ?? '');
      final date = parsed ?? _safeDate(b['created_date']);
      return _isSameDay(date, now);
    }).toList();

    final revenueTodayOrders = todayOrders.where((o) => _display(o['status']).toLowerCase() != 'cancelled').toList();
    final revenueToday = revenueTodayOrders.fold<int>(0, (sum, o) {
      final total = o['total'];
      if (total is int) return sum + total;
      return sum + (int.tryParse(total?.toString() ?? '') ?? 0);
    });

    final cancelledOrders = orders.where((o) => _display(o['status']).toLowerCase() == 'cancelled').toList();
    final cancelledBookings = bookings.where((b) => _display(b['status']).toLowerCase() == 'cancelled').toList();
    final outOfStockItems = menuItems.where((m) => m['is_available'] == false).toList();

    return _AdminDashboardData(
      todayOrders: todayOrders,
      pendingOrders: pendingOrders,
      todayBookings: todayBookings,
      revenueTodayOrders: revenueTodayOrders,
      cancelledOrders: cancelledOrders,
      cancelledBookings: cancelledBookings,
      revenueToday: revenueToday,
      outOfStockItems: outOfStockItems,
      recentOrders: orders.take(5).toList(),
      recentBookings: bookings.take(5).toList(),
    );
  }

  DateTime _safeDate(dynamic value) {
    if (value is DateTime) return value;
    return DateTime.tryParse(value?.toString() ?? '') ?? DateTime.now();
  }

  bool _isSameDay(DateTime left, DateTime right) {
    return left.year == right.year && left.month == right.month && left.day == right.day;
  }

  String _display(dynamic value, {String fallback = '-'}) {
    final text = value?.toString().trim();
    if (text == null || text.isEmpty) return fallback;
    return text;
  }

  // ── Stagger animation helper ──────────────────────────────────
  Animation<double> _staggerAnimation(int index, int total) {
    final start = index / total;
    final end = (index + 1) / total;
    return CurvedAnimation(
      parent: _staggerController,
      curve: Interval(start, end, curve: Curves.easeOut),
    );
  }

  // ── Themes ────────────────────────────────────────────────────
  ({Color card, Color icon, Color text, IconData iconData}) _metricTheme(String title) {
    switch (title) {
      case 'Today\'s Orders':
        return (
          card: const Color(0xFFFFF2F1),
          icon: const Color(0xFFD32F2F),
          text: const Color(0xFFB71C1C),
          iconData: Icons.receipt_long_outlined,
        );
      case 'Pending Orders':
        return (
          card: const Color(0xFFFFF8E6),
          icon: const Color(0xFFEF6C00),
          text: const Color(0xFFE65100),
          iconData: Icons.pending_actions_outlined,
        );
      case 'Today\'s Bookings':
        return (
          card: const Color(0xFFEFF8F2),
          icon: const Color(0xFF2E7D32),
          text: const Color(0xFF1B5E20),
          iconData: Icons.table_restaurant_outlined,
        );
      case 'Revenue Today':
        return (
          card: const Color(0xFFE9F6FF),
          icon: const Color(0xFF0277BD),
          text: const Color(0xFF01579B),
          iconData: Icons.attach_money_outlined,
        );
      case 'Cancelled':
        return (
          card: const Color(0xFFFFECEC),
          icon: const Color(0xFFC62828),
          text: const Color(0xFFB71C1C),
          iconData: Icons.cancel_outlined,
        );
      default:
        return (
          card: const Color(0xFFF3F0FF),
          icon: const Color(0xFF5E35B1),
          text: const Color(0xFF4527A0),
          iconData: Icons.inventory_2_outlined,
        );
    }
  }

  void _showMetricDetails(String title, List<Widget> rows) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              Flexible(
                child: rows.isEmpty
                    ? const Center(child: Text('No details found'))
                    : ListView.separated(
                        shrinkWrap: true,
                        itemCount: rows.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (_, i) => rows[i],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _detailCard({required String title, String? subtitle, String? trailing}) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.grey.shade100,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
                if (subtitle != null) ...[
                  const SizedBox(height: 4),
                  Text(subtitle, style: TextStyle(color: Colors.grey.shade700, fontSize: 12)),
                ],
              ],
            ),
          ),
          if (trailing != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: Colors.red.shade50,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(trailing, style: TextStyle(color: Colors.red.shade700, fontWeight: FontWeight.w700)),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      appBar: widget.showAppBar
          ? AppBar(
              title: const Text('Admin Dashboard', style: TextStyle(fontWeight: FontWeight.bold)),
              backgroundColor: Colors.red.shade700,
              actions: [
                IconButton(
                  tooltip: 'Admin Profile',
                  icon: const Icon(Icons.account_circle_outlined),
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const ProfilePage()),
                    );
                  },
                ),
              ],
            )
          : null,
      body: FutureBuilder<_AdminDashboardData>(
        future: _dashboardFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.dashboard_customize_outlined, size: 64),
                    const SizedBox(height: 16),
                    const Text('Unable to load admin dashboard', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
                    const SizedBox(height: 8),
                    Text(snapshot.error.toString(), textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: _refresh,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.red.shade700,
                        foregroundColor: Colors.white,
                      ),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            );
          }

          final data = snapshot.data!;
          return RefreshIndicator(
            onRefresh: _refresh,
            child: FadeTransition(
              opacity: _fadeController,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  // ── Hero Banner ──────────────────────────────────
                  _buildHeroBanner(data),
                  const SizedBox(height: 20),

                  // ── Delivery Info Strip ──────────────────────────
                  _buildLiveIndicator(),
                  const SizedBox(height: 20),

                  const Text('Today at a glance', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 14),

                  // ── Animated Metric Cards ───────────────────────
                  _buildMetricGrid(data),
                  const SizedBox(height: 20),

                  // ── Recent Orders ───────────────────────────────
                  _sectionCard(
                    title: 'Recent Orders',
                    child: Column(
                      children: data.recentOrders.isEmpty
                        ? const [Padding(padding: EdgeInsets.symmetric(vertical: 10), child: Text('No recent orders'))]
                        : data.recentOrders.map((o) => _recentOrderCard(o)).toList(),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // ── Recent Bookings ─────────────────────────────
                  _sectionCard(
                    title: 'Recent Bookings',
                    child: Column(
                      children: data.recentBookings.isEmpty
                        ? const [Padding(padding: EdgeInsets.symmetric(vertical: 10), child: Text('No recent bookings'))]
                        : data.recentBookings.map((b) => _recentBookingCard(b)).toList(),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // ── Hero Banner (matches user home) ──────────────────────────
  Widget _buildHeroBanner(_AdminDashboardData data) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [Colors.red.shade700, Colors.orange.shade600],
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 10)],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  "Welcome, Admin 👨‍🍳",
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  "${data.todayOrders.length} orders today · \$${data.revenueToday} revenue",
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                ),
              ],
            ),
          ),
          SizedBox(
            width: 80,
            child: Lottie.asset("assets/lottie/home_animation.json"),
          ),
        ],
      ),
    );
  }

  // ── Live Indicator (matches user delivery strip) ─────────────
  Widget _buildLiveIndicator() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 8)],
      ),
      child: Row(
        children: [
          ScaleTransition(
            scale: Tween(begin: 0.8, end: 1.2).animate(_pulseController),
            child: Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: Colors.green.shade600,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(color: Colors.green.shade200, blurRadius: 6, spreadRadius: 2),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          const Text(
            "Live — Real-time updates active",
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
          ),
          const Spacer(),
          ScaleTransition(
            scale: Tween(begin: 0.95, end: 1.1).animate(_pulseController),
            child: SizedBox(
              height: 50,
              child: Lottie.asset("assets/lottie/food_delivery.json"),
            ),
          ),
        ],
      ),
    );
  }

  // ── Metric Grid with staggered animation ─────────────────────
  Widget _buildMetricGrid(_AdminDashboardData data) {
    final metrics = [
      _MetricItem('Today\'s Orders', data.todayOrders.length.toString(), () {
        _showMetricDetails('Today\'s Orders', data.todayOrders.map((o) => _detailCard(
          title: _display(o['customer_name'], fallback: _display(o['id'])),
          subtitle: '\$${o['total'] ?? 0}',
          trailing: _display(o['status']),
        )).toList());
      }),
      _MetricItem('Pending Orders', data.pendingOrders.length.toString(), () {
        _showMetricDetails('Pending Orders', data.pendingOrders.map((o) => _detailCard(
          title: _display(o['customer_name'], fallback: _display(o['id'])),
          subtitle: '\$${o['total'] ?? 0}',
          trailing: _display(o['status']),
        )).toList());
      }),
      _MetricItem('Today\'s Bookings', data.todayBookings.length.toString(), () {
        _showMetricDetails('Today\'s Bookings', data.todayBookings.map((b) => _detailCard(
          title: _display(b['customer_name'], fallback: _display(b['id'])),
          subtitle: '${_display(b['date'])}  ${_display(b['time'])}',
          trailing: _display(b['status']),
        )).toList());
      }),
      _MetricItem('Revenue Today', '\$${data.revenueToday}', () {
        _showMetricDetails('Revenue Today', data.revenueTodayOrders.map((o) => _detailCard(
          title: _display(o['customer_name'], fallback: _display(o['id'])),
          subtitle: 'Included in revenue',
          trailing: '\$${o['total'] ?? 0}',
        )).toList());
      }),
      _MetricItem('Cancelled', (data.cancelledOrders.length + data.cancelledBookings.length).toString(), () {
        _showMetricDetails('Cancelled', [
          ...data.cancelledOrders.map((o) => _detailCard(
            title: 'Order: ${_display(o['customer_name'], fallback: _display(o['id']))}',
            subtitle: '\$${o['total'] ?? 0}',
            trailing: 'Cancelled',
          )),
          ...data.cancelledBookings.map((b) => _detailCard(
            title: 'Booking: ${_display(b['customer_name'], fallback: _display(b['id']))}',
            subtitle: '${_display(b['date'])}  ${_display(b['time'])}',
            trailing: 'Cancelled',
          )),
        ]);
      }),
      _MetricItem('Out of Stock', data.outOfStockItems.length.toString(), () {
        _showMetricDetails('Out of Stock', data.outOfStockItems.map((m) => _detailCard(
          title: _display(m['name']),
          subtitle: _display(m['category']),
          trailing: '\$${m['price'] ?? 0}',
        )).toList());
      }),
    ];

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: 1.2,
      ),
      itemCount: metrics.length,
      itemBuilder: (_, i) {
        final m = metrics[i];
        final anim = _staggerAnimation(i, metrics.length);
        return FadeTransition(
          opacity: anim,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.3),
              end: Offset.zero,
            ).animate(anim),
            child: _metricCard(m.title, m.value, onTap: m.onTap),
          ),
        );
      },
    );
  }

  Widget _metricCard(String title, String value, {required VoidCallback onTap}) {
    final theme = _metricTheme(title);
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: theme.card,
          borderRadius: BorderRadius.circular(18),
          boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 6)],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: theme.icon.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(theme.iconData, color: theme.icon, size: 20),
            ),
            const Spacer(),
            Text(
              value,
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: theme.text),
            ),
            const SizedBox(height: 4),
            Text(title, style: TextStyle(color: Colors.grey.shade800, fontWeight: FontWeight.w700, fontSize: 12)),
          ],
        ),
      ),
    );
  }

  Widget _sectionCard({required String title, required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 8)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              const Spacer(),
              Icon(Icons.arrow_forward_ios, size: 14, color: Colors.grey.shade400),
            ],
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }

  Widget _recentOrderCard(Map<String, dynamic> order) {
    final status = _display(order['status']);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.grey.shade100, borderRadius: BorderRadius.circular(16)),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.red.shade50,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(Icons.receipt_long, color: Colors.red.shade700, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_display(order['customer_name'], fallback: _display(order['id'])), style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text('\$${order['total'] ?? 0}', style: TextStyle(color: Colors.grey.shade600, fontSize: 13)),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(color: Colors.red.shade50, borderRadius: BorderRadius.circular(999)),
            child: Text(status, style: TextStyle(color: Colors.red.shade700, fontSize: 12, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  Widget _recentBookingCard(Map<String, dynamic> booking) {
    final status = _display(booking['status']);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.grey.shade100, borderRadius: BorderRadius.circular(16)),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.green.shade50,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(Icons.table_restaurant, color: Colors.green.shade700, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_display(booking['customer_name'], fallback: _display(booking['id'])), style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text('${booking['date'] ?? '-'}  ${booking['time'] ?? ''}', style: TextStyle(color: Colors.grey.shade600, fontSize: 13)),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(color: Colors.red.shade50, borderRadius: BorderRadius.circular(999)),
            child: Text(status, style: TextStyle(color: Colors.red.shade700, fontSize: 12, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }
}

class _MetricItem {
  final String title;
  final String value;
  final VoidCallback onTap;
  const _MetricItem(this.title, this.value, this.onTap);
}

class _AdminDashboardData {
  final List<Map<String, dynamic>> todayOrders;
  final List<Map<String, dynamic>> pendingOrders;
  final List<Map<String, dynamic>> todayBookings;
  final List<Map<String, dynamic>> revenueTodayOrders;
  final List<Map<String, dynamic>> cancelledOrders;
  final List<Map<String, dynamic>> cancelledBookings;
  final int revenueToday;
  final List<Map<String, dynamic>> outOfStockItems;
  final List<Map<String, dynamic>> recentOrders;
  final List<Map<String, dynamic>> recentBookings;

  const _AdminDashboardData({
    required this.todayOrders,
    required this.pendingOrders,
    required this.todayBookings,
    required this.revenueTodayOrders,
    required this.cancelledOrders,
    required this.cancelledBookings,
    required this.revenueToday,
    required this.outOfStockItems,
    required this.recentOrders,
    required this.recentBookings,
  });
}
