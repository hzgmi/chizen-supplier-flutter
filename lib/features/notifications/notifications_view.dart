import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/format.dart';
import '../../data/models.dart';
import '../../state/supplier_controller.dart';
import '../../widgets/common.dart';

/// سجل التنبيهات الفورية (تنبيهات المخزون المنخفض) مع تعليمها كمقروءة.
class NotificationsView extends StatelessWidget {
  const NotificationsView({super.key});

  @override
  Widget build(BuildContext context) {
    final c = SupplierScope.of(context);
    final list = c.notifications;
    final unread = c.unreadNotifications;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'التنبيهات',
                  style: TextStyle(
                    fontFamily: 'Tajawal',
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  unread > 0
                      ? '$unread تنبيه غير مقروء من أصل ${list.length}'
                      : 'جميع التنبيهات مقروءة (${list.length})',
                  style: const TextStyle(
                    fontFamily: 'Tajawal',
                    fontSize: 12,
                    color: ChzColors.violetSoft,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            if (unread > 0)
              GradientButton(
                label: 'تعليم الكل كمقروء',
                icon: Icons.done_all_rounded,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                fontSize: 12,
                onPressed: c.markAllNotificationsRead,
              ),
          ],
        ),
        const SizedBox(height: 16),
        if (list.isEmpty)
          const ChzCard(
            child: EmptyState(
              icon: '🔔',
              text: 'لا توجد تنبيهات بعد.\nستظهر هنا تنبيهات المخزون المنخفض فور حفظ أي تعديل يصل بالمنتج إلى حد التنبيه.',
            ),
          )
        else
          Column(
            children: [
              for (final n in list) ...[
                _NotificationTile(notification: n),
                const SizedBox(height: 10),
              ],
            ],
          ),
      ],
    );
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({required this.notification});

  final Map<String, dynamic> notification;

  @override
  Widget build(BuildContext context) {
    final c = SupplierScope.read(context);
    final id = asString(notification['id']);
    final isRead = notification['read'] == true;
    final title = asString(notification['title']).trim().isEmpty
        ? 'تنبيه مخزون'
        : asString(notification['title']).trim();
    final body = asString(notification['body']).trim();
    final created = asDate(notification['createdAt'] ?? notification['timestamp']);
    final stock = asDouble(notification['stock']);
    final threshold = asDouble(notification['threshold']);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: isRead ? null : () => c.markNotificationRead(id),
        child: ChzCard(
          padding: const EdgeInsets.all(13),
          borderColor: isRead ? ChzColors.border : const Color(0x77F59E0B),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: isRead ? const Color(0x269B4DFF) : const Color(0x33F59E0B),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  isRead ? '🔔' : '⚠️',
                  style: const TextStyle(fontSize: 19),
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            style: const TextStyle(
                              fontFamily: 'Tajawal',
                              fontSize: 13.5,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        if (!isRead)
                          Container(
                            width: 9,
                            height: 9,
                            decoration: const BoxDecoration(
                              color: ChzColors.amber,
                              shape: BoxShape.circle,
                            ),
                          ),
                      ],
                    ),
                    if (body.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        body,
                        style: const TextStyle(
                          fontFamily: 'Tajawal',
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: ChzColors.violetSoft,
                          height: 1.6,
                        ),
                      ),
                    ],
                    const SizedBox(height: 7),
                    Wrap(
                      spacing: 8,
                      runSpacing: 5,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (stock > 0 || threshold > 0)
                          ToneBadge(
                            label: 'المتبقي ${formatInt(stock)} · الحد ${formatInt(threshold)}',
                            tone: stock <= 0 ? 'red' : 'amber',
                          ),
                        ToneBadge(
                          label: created == null ? 'تنبيه فوري' : formatDateTime(created),
                          tone: 'violet',
                        ),
                        if (!isRead)
                          const ToneBadge(label: 'غير مقروء — اضغط للتعليم', tone: 'blue'),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
