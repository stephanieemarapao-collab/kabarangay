import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../auth/auth.dart';
import '../db.dart';
import '../http/api.dart';

/// In-app notification inbox: /api/notifications
Router notificationRoutes(Db db) => Router()
  ..get('/', (Request r) async {
    final u = requireUser(r);
    final p = paging(r);
    final rows = await db.query('''
      SELECT id, kind, title, body, target_ref, read_at, created_at
      FROM notifications WHERE user_id = @u
      ORDER BY created_at DESC LIMIT @l OFFSET @o''',
        params: {'u': u.id, 'l': p.limit, 'o': p.offset});
    final unread = await db.one(
        'SELECT count(*) AS n FROM notifications WHERE user_id = @u AND read_at IS NULL',
        params: {'u': u.id});
    return json({
      'items': [
        for (final n in rows)
          {
            'id': n['id'],
            'kind': n['kind'],
            'title': n['title'],
            'body': n['body'],
            'targetRef': n['target_ref'],
            'read': n['read_at'] != null,
            'createdAt': n['created_at'],
          }
      ],
      'unread': unread!['n'],
      'page': p.page,
    });
  })
  ..post('/<id|[0-9]+>/read', (Request r, String id) async {
    final u = requireUser(r);
    await db.query('''UPDATE notifications SET read_at = now()
        WHERE id = @id AND user_id = @u AND read_at IS NULL''',
        params: {'id': int.parse(id), 'u': u.id});
    return json({'ok': true});
  })
  ..post('/read-all', (Request r) async {
    final u = requireUser(r);
    await db.query('''UPDATE notifications SET read_at = now()
        WHERE user_id = @u AND read_at IS NULL''', params: {'u': u.id});
    return json({'ok': true});
  });
