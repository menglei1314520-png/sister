import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

const hasVoice = false; // 仓库里放了 reminder.mp3 时，打包脚本会自动改成 true
const waterGoal = 8;
const tips = [
  '站起来走两分钟', '转转肩膀，伸个懒腰', '活动一下手腕和脚踝',
  '看看远处，让眼睛休息一下', '慢慢深呼吸三次', '喝口水，顺便动一动', '轻轻转转脖子（慢一点）',
];
const gentle = ['坐着也行，慢慢深呼吸三次', '轻轻转转手腕', '看看远处，放松一下眼睛', '喝口水，歇一歇'];
const defaultNotes = [
  '你已经很棒了 💚',
  '慢慢来，每一步都算数 🌱',
  '动一动，小植物也会替你开心哦 🪴',
  '今天的你，比昨天多了一点点力气 ✨',
  '伸个懒腰，像小猫一样舒服 🐱',
  '有人在偷偷为你骄傲 🥰',
  '喝口水，给自己充充电 🔋',
  '不用做得完美，做了就很好 👍',
  '你不是一个人，我一直在～',
  '活动完，奖励自己一个小零食吧 🍪',
  '肩膀放松，把烦恼抖掉 ☁️',
  '给身体一个小拥抱 🤗',
  '今天也要好好照顾自己 🌼',
  '动一动，心情也会变轻快 🎈',
  '小植物说：好想看你动一动 🌿',
  '累了就歇着，歇好了再继续 ☕',
  '你做得比你以为的好很多 🌟',
  '给自己打 100 分，因为你来了 💯',
  '慢动作也是动作，冠军级别 🏆',
  '深呼吸，把好运吸进来 🍀',
  '先从站起来走两步开始 👣',
  '对自己温柔一点 💗',
  '今天的阳光，也在等你 ☀️',
  '你笑起来的时候，世界会亮一点 😊',
];
const seeds = [Colors.green, Colors.pink, Colors.blue, Colors.deepPurple, Colors.orange];
const wd = ['一', '二', '三', '四', '五', '六', '日'];

final plugin = FlutterLocalNotificationsPlugin();
final store = Store();

NotificationDetails nd(String body) => NotificationDetails(
      android: AndroidNotificationDetails(
        hasVoice ? 'move_voice' : 'move_reminder', '活动提醒',
        channelDescription: '定时提醒活动身体',
        importance: Importance.high,
        priority: Priority.high,
        styleInformation: BigTextStyleInformation(body),
        sound: hasVoice ? const RawResourceAndroidNotificationSound('reminder') : null,
      ),
    );

String fmt(int m) =>
    '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';

class Store extends ChangeNotifier {
  late SharedPreferences sp;
  bool enabled = true, lunchOn = true, light = false;
  int interval = 30, start = 540, end = 1260, lunchS = 720, lunchE = 840, theme = 0;
  List<String> notes = List.of(defaultNotes), items = [];
  Map<String, dynamic> log = {};

  String keyOf(DateTime d) => d.toIso8601String().substring(0, 10);
  String get today => keyOf(DateTime.now());
  Map<String, dynamic> day(String k) {
    log[k] ??= <String, dynamic>{'d': 0, 'w': 0, 'm': 0};
    return log[k] as Map<String, dynamic>;
  }

  int get todayDone => (log[today]?['d'] ?? 0) as int;
  int get total => log.values.fold<int>(0, (a, v) => a + (v['d'] as int));
  int get streak {
    var n = 0;
    var d = DateTime.now();
    if (todayDone == 0) d = d.subtract(const Duration(days: 1));
    while (((log[keyOf(d)]?['d'] ?? 0) as int) > 0) {
      n++;
      d = d.subtract(const Duration(days: 1));
    }
    return n;
  }

  String get plant {
    final t = total;
    return t < 5 ? '🌱' : t < 20 ? '🌿' : t < 50 ? '🪴' : t < 100 ? '🌳' : '🌸';
  }

  int get stage {
    final t = total;
    return t < 5 ? 1 : t < 20 ? 2 : t < 50 ? 3 : t < 100 ? 4 : 5;
  }

  String get stageName => const ['刚发芽', '长叶子', '小盆栽', '小树', '开花啦'][stage - 1];

  int? get toNext {
    for (final n in [5, 20, 50, 100]) {
      if (total < n) return n - total;
    }
    return null;
  }

  void refresh() => notifyListeners();

  Future<void> load() async {
    sp = await SharedPreferences.getInstance();
    enabled = sp.getBool('enabled') ?? true;
    lunchOn = sp.getBool('lunchOn') ?? true;
    light = sp.getBool('light') ?? false;
    interval = sp.getInt('interval') ?? 30;
    start = sp.getInt('start') ?? 540;
    end = sp.getInt('end') ?? 1260;
    lunchS = sp.getInt('lunchS') ?? 720;
    lunchE = sp.getInt('lunchE') ?? 840;
    theme = sp.getInt('theme') ?? 0;
    notes = sp.getStringList('notes') ?? List.of(defaultNotes);
    items = sp.getStringList('items') ?? [];
    log = jsonDecode(sp.getString('log') ?? '{}');
    notifyListeners();
  }

  Future<void> save() async {
    if (log.length > 60) {
      final k = log.keys.toList()..sort();
      for (final x in k.take(log.length - 60)) {
        log.remove(x);
      }
    }
    await sp.setBool('enabled', enabled);
    await sp.setBool('lunchOn', lunchOn);
    await sp.setBool('light', light);
    await sp.setInt('interval', interval);
    await sp.setInt('start', start);
    await sp.setInt('end', end);
    await sp.setInt('lunchS', lunchS);
    await sp.setInt('lunchE', lunchE);
    await sp.setInt('theme', theme);
    await sp.setStringList('notes', notes);
    await sp.setStringList('items', items);
    await sp.setString('log', jsonEncode(log));
    notifyListeners();
  }

  Future<void> apply() async {
    await save();
    await reschedule();
  }

  Future<void> reschedule() async {
    await plugin.cancelAll();
    if (!enabled && items.isEmpty) return;
    final rnd = Random();
    var id = 1;
    if (enabled) {
      final step = light ? interval * 2 : interval;
      final pool = light ? gentle : tips;
      for (var t = start; t <= end; t += step) {
        if (lunchOn && t >= lunchS && t <= lunchE) continue;
        final note = notes.isEmpty ? '' : '\n${notes[rnd.nextInt(notes.length)]}';
        await schedule(id++, t, '该活动一下啦 🌿', '${pool[rnd.nextInt(pool.length)]}$note');
      }
    }
    for (var i = 0; i < items.length; i++) {
      final p = items[i].split('|');
      await schedule(1000 + i, int.parse(p[1]), '⏰ ${p[0]}', '到时间啦～');
    }
  }
}

Future<void> schedule(int id, int minutes, String title, String body) async {
  final now = DateTime.now();
  var local = DateTime(now.year, now.month, now.day, minutes ~/ 60, minutes % 60);
  if (!local.isAfter(now)) local = local.add(const Duration(days: 1));
  final when = tz.TZDateTime.from(local, tz.UTC);
  Future<void> go(AndroidScheduleMode mode) => plugin.zonedSchedule(
        id, title, body, when, nd(body),
        androidScheduleMode: mode,
        uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: DateTimeComponents.time,
      );
  try {
    await go(AndroidScheduleMode.exactAllowWhileIdle);
  } catch (_) {
    await go(AndroidScheduleMode.inexactAllowWhileIdle);
  }
}

class PlantView extends StatelessWidget {
  final double size;
  const PlantView(this.size, {super.key});
  @override
  Widget build(BuildContext context) => Image.asset(
        'assets/plant${store.stage}.png',
        width: size,
        height: size,
        errorBuilder: (_, __, ___) => Text(store.plant, style: TextStyle(fontSize: size * 0.6)),
      );
}

void toast(BuildContext c, String m) {
  if (c.mounted) ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m)));
}

Future<int?> pickTime(BuildContext c, int cur) async {
  final t = await showTimePicker(
      context: c, initialTime: TimeOfDay(hour: cur ~/ 60, minute: cur % 60));
  return t == null ? null : t.hour * 60 + t.minute;
}

Future<String?> ask(BuildContext c, String title) {
  final ctl = TextEditingController();
  return showDialog<String>(
    context: c,
    builder: (dc) => AlertDialog(
      title: Text(title),
      content: TextField(controller: ctl, autofocus: true),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dc), child: const Text('取消')),
        FilledButton(
            onPressed: () => Navigator.pop(dc, ctl.text.trim().replaceAll('|', ' ')),
            child: const Text('确定')),
      ],
    ),
  );
}

Widget box(Widget child) => Card(
    margin: const EdgeInsets.only(bottom: 12),
    child: Padding(padding: const EdgeInsets.all(16), child: child));

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  tzdata.initializeTimeZones();
  await plugin.initialize(const InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher')));
  await plugin
      .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
      ?.requestNotificationsPermission();
  await store.load();
  await store.reschedule();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (_, __) => MaterialApp(
          title: '活动提醒',
          debugShowCheckedModeBanner: false,
          themeMode: ThemeMode.system,
          theme: ThemeData(colorSchemeSeed: seeds[store.theme], useMaterial3: true),
          darkTheme: ThemeData(
              colorSchemeSeed: seeds[store.theme],
              brightness: Brightness.dark,
              useMaterial3: true),
          home: const Shell(),
        ),
      );
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int i = 0;
  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
            child: IndexedStack(index: i, children: const [TodayPage(), RemindPage(), GrowthPage()])),
        bottomNavigationBar: NavigationBar(
          selectedIndex: i,
          onDestinationSelected: (v) => setState(() => i = v),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.favorite_rounded), label: '今天'),
            NavigationDestination(icon: Icon(Icons.notifications_active_rounded), label: '提醒'),
            NavigationDestination(icon: Icon(Icons.spa_rounded), label: '成长'),
          ],
        ),
      );
}

// ---------------- 今天 ----------------
class TodayPage extends StatefulWidget {
  const TodayPage({super.key});
  @override
  State<TodayPage> createState() => _TodayState();
}

class _TodayState extends State<TodayPage> {
  final note = store.notes.isEmpty ? '' : store.notes[Random().nextInt(store.notes.length)];

  void rebuild() => setState(() {});
  @override
  void initState() {
    super.initState();
    store.addListener(rebuild);
  }

  @override
  void dispose() {
    store.removeListener(rebuild);
    super.dispose();
  }

  Future<void> done() async {
    store.day(store.today)['d'] = store.todayDone + 1;
    await store.save();
    toast(context, '${store.todayDone} 次啦！${store.notes.isEmpty ? '' : store.notes[Random().nextInt(store.notes.length)]}');
  }

  Future<void> session() async {
    final ok = await showDialog<bool>(context: context, builder: (_) => const Session());
    if (ok == true) await done();
  }

  Future<void> mood(int m) async {
    store.day(store.today)['m'] = m;
    await store.save();
    if (m == 3 && !store.light && mounted) {
      final yes = await showDialog<bool>(
        context: context,
        builder: (dc) => AlertDialog(
          title: const Text('今天辛苦了 🤍'),
          content: const Text('要不要开启"轻松模式"？提醒间隔会加倍，也只提醒很轻柔的动作。'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dc, false), child: const Text('不用')),
            FilledButton(onPressed: () => Navigator.pop(dc, true), child: const Text('开启')),
          ],
        ),
      );
      if (yes == true) {
        store.light = true;
        await store.apply();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final h = DateTime.now().hour;
    final hi = h < 11 ? '早上好' : h < 14 ? '中午好' : h < 18 ? '下午好' : '晚上好';
    final goal = max(1, (store.end - store.start) ~/ max(1, store.interval) + 1);
    final cs = Theme.of(context).colorScheme;
    final d = store.day(store.today);
    return ListView(padding: const EdgeInsets.all(16), children: [
        Text('$hi 🌤', style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 12),
        Card(
          color: cs.primaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(children: [
              SizedBox(
                width: 140, height: 140,
                child: Stack(alignment: Alignment.center, children: [
                  SizedBox(
                      width: 140, height: 140,
                      child: CircularProgressIndicator(
                          value: min(1.0, store.todayDone / goal), strokeWidth: 10)),
                  const PlantView(104),
                ]),
              ),
              const SizedBox(height: 12),
              Text('今天已活动 ${store.todayDone} 次', style: Theme.of(context).textTheme.titleLarge),
              if (store.light) const Text('🌙 轻松模式已开启'),
              const SizedBox(height: 12),
              FilledButton.icon(onPressed: done, icon: const Icon(Icons.check), label: const Text('我动了！')),
              TextButton.icon(onPressed: session, icon: const Icon(Icons.self_improvement), label: const Text('跟着做 2 分钟')),
            ]),
          ),
        ),
        if (note.isNotEmpty) box(Text('💌 $note', style: Theme.of(context).textTheme.titleMedium)),
        box(Row(children: [
          const Text('💧 喝水', style: TextStyle(fontSize: 18)),
          const Spacer(),
          IconButton(
              onPressed: () async {
                d['w'] = max(0, (d['w'] as int) - 1);
                await store.save();
              },
              icon: const Icon(Icons.remove_circle_outline)),
          Text('${d['w']} / $waterGoal 杯', style: const TextStyle(fontSize: 18)),
          IconButton(
              onPressed: () async {
                d['w'] = (d['w'] as int) + 1;
                await store.save();
              },
              icon: const Icon(Icons.add_circle_outline)),
        ])),
        box(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('今天感觉怎么样？', style: TextStyle(fontSize: 18)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            for (final m in [(1, '😊 状态好'), (2, '😐 一般'), (3, '😣 不太舒服')])
              ChoiceChip(label: Text(m.$2), selected: d['m'] == m.$1, onSelected: (_) => mood(m.$1)),
          ]),
        ])),
      ]);
  }
}

class Session extends StatefulWidget {
  const Session({super.key});
  @override
  State<Session> createState() => _SessionState();
}

class _SessionState extends State<Session> with SingleTickerProviderStateMixin {
  late final AnimationController ac =
      AnimationController(vsync: this, duration: const Duration(seconds: 4))..repeat(reverse: true);
  int left = 120;
  Timer? tm;
  final tip = tips[Random().nextInt(tips.length)];

  @override
  void initState() {
    super.initState();
    tm = Timer.periodic(const Duration(seconds: 1), (_) {
      if (left <= 1) {
        Navigator.pop(context, true);
      } else {
        setState(() => left--);
      }
    });
  }

  @override
  void dispose() {
    tm?.cancel();
    ac.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('跟着做 2 分钟'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(tip, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 20),
          ScaleTransition(
            scale: Tween(begin: 0.6, end: 1.0).animate(CurvedAnimation(parent: ac, curve: Curves.easeInOut)),
            child: Container(
                width: 110, height: 110,
                decoration: BoxDecoration(
                    shape: BoxShape.circle, color: Theme.of(context).colorScheme.primaryContainer)),
          ),
          const SizedBox(height: 20),
          const Text('圆圈变大时吸气，变小时呼气'),
          Text('${left ~/ 60}:${(left % 60).toString().padLeft(2, '0')}',
              style: Theme.of(context).textTheme.headlineSmall),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('先不做了')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('做完啦')),
        ],
      );
}

// ---------------- 提醒设置 ----------------
class RemindPage extends StatefulWidget {
  const RemindPage({super.key});
  @override
  State<RemindPage> createState() => _RemindState();
}

class _RemindState extends State<RemindPage> {
  final ctl = TextEditingController(text: '${store.interval}');

  Future<void> apply() async {
    final v = int.tryParse(ctl.text.trim());
    if (v == null || v < 5 || v > 600) return toast(context, '间隔请填 5～600 分钟');
    if (store.end <= store.start) return toast(context, '结束时间要晚于开始时间');
    if ((store.end - store.start) ~/ (store.light ? v * 2 : v) + 1 > 200) {
      return toast(context, '提醒太密了，请把间隔调大一点');
    }
    store.interval = v;
    await store.apply();
    toast(context, '已生效 ✅');
  }

  Widget timeTile(String t, int v, void Function(int) set) => ListTile(
      title: Text(t),
      trailing: Text(fmt(v)),
      onTap: () async {
        final r = await pickTime(context, v);
        if (r != null) {
          set(r);
          store.refresh();
        }
      });

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (_, __) => ListView(padding: const EdgeInsets.all(16), children: [
          Text('提醒设置', style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 12),
          box(Column(children: [
            SwitchListTile(
                title: const Text('开启活动提醒'),
                value: store.enabled,
                onChanged: (v) {
                  store.enabled = v;
                  store.refresh();
                }),
            TextField(
              controller: ctl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: '每隔多久提醒一次', suffixText: '分钟'),
            ),
            Wrap(spacing: 8, children: [
              for (final m in [15, 30, 45, 60, 90])
                ActionChip(label: Text('$m 分钟'), onPressed: () => ctl.text = '$m'),
            ]),
            timeTile('每天从', store.start, (r) => store.start = r),
            timeTile('每天到', store.end, (r) => store.end = r),
            SwitchListTile(
                title: const Text('午休时不打扰'),
                value: store.lunchOn,
                onChanged: (v) {
                  store.lunchOn = v;
                  store.refresh();
                }),
            if (store.lunchOn) ...[
              timeTile('午休开始', store.lunchS, (r) => store.lunchS = r),
              timeTile('午休结束', store.lunchE, (r) => store.lunchE = r),
            ],
            SwitchListTile(
                title: const Text('🌙 轻松模式'),
                subtitle: const Text('间隔加倍，只提醒轻柔的动作'),
                value: store.light,
                onChanged: (v) {
                  store.light = v;
                  store.refresh();
                }),
          ])),
          box(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('⏰ 每天定时事项（吃药、复诊、休息等）', style: TextStyle(fontSize: 16)),
            for (var i = 0; i < store.items.length; i++)
              ListTile(
                title: Text(store.items[i].split('|')[0]),
                subtitle: Text(fmt(int.parse(store.items[i].split('|')[1]))),
                trailing: IconButton(
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () {
                      store.items.removeAt(i);
                      store.refresh();
                    }),
              ),
            TextButton.icon(
                onPressed: () async {
                  final name = await ask(context, '事项名称');
                  if (name == null || name.isEmpty || !context.mounted) return;
                  final t = await pickTime(context, 480);
                  if (t == null) return;
                  store.items.add('$name|$t');
                  store.refresh();
                },
                icon: const Icon(Icons.add),
                label: const Text('添加事项')),
          ])),
          box(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('💌 小纸条（会随机出现在提醒里）', style: TextStyle(fontSize: 16)),
            for (var i = 0; i < store.notes.length; i++)
              ListTile(
                title: Text(store.notes[i]),
                trailing: IconButton(
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () {
                      store.notes.removeAt(i);
                      store.refresh();
                    }),
              ),
            TextButton.icon(
                onPressed: () async {
                  final t = await ask(context, '写一句话');
                  if (t != null && t.isNotEmpty) {
                    store.notes.add(t);
                    store.refresh();
                  }
                },
                icon: const Icon(Icons.add),
                label: const Text('添加一句')),
          ])),
          box(Row(children: [
            const Text('主题颜色  '),
            for (var i = 0; i < seeds.length; i++)
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: GestureDetector(
                  onTap: () {
                    store.theme = i;
                    store.refresh();
                  },
                  child: CircleAvatar(
                      radius: 16,
                      backgroundColor: seeds[i],
                      child: store.theme == i ? const Icon(Icons.check, color: Colors.white, size: 18) : null),
                ),
              ),
          ])),
          FilledButton(onPressed: apply, child: const Text('保存并生效')),
          TextButton(
              onPressed: () => plugin.show(9999, '该活动一下啦 🌿', '这是一条测试提醒', nd('这是一条测试提醒')),
              child: const Text('发一条测试提醒')),
          const SizedBox(height: 8),
          const Text('小提示：请在手机"设置 → 应用 → 活动提醒"里，把电池设为"不限制/允许后台运行"，并允许通知，否则提醒可能变晚或不响。',
              style: TextStyle(color: Colors.grey)),
        ]),
      );
}

// ---------------- 成长 ----------------
class GrowthPage extends StatelessWidget {
  const GrowthPage({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (_, __) {
          final now = DateTime.now();
          final days = [for (var i = 6; i >= 0; i--) now.subtract(Duration(days: i))];
          final vals = [for (final d in days) ((store.log[store.keyOf(d)]?['d'] ?? 0) as int)];
          final mx = max(4, vals.fold<int>(0, (a, b) => a > b ? a : b));
          final water = store.log.values.any((v) => (v['w'] as int) >= waterGoal);
          final badges = [
            ('🌱 第一次活动', store.total >= 1),
            ('🔥 连续 3 天', store.streak >= 3),
            ('💪 累计 50 次', store.total >= 50),
            ('💧 喝水达标', water),
            ('🌸 累计 100 次', store.total >= 100),
          ];
          return ListView(padding: const EdgeInsets.all(16), children: [
            Text('我的成长', style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 12),
            box(Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
              Column(children: [const PlantView(88), Text(store.stageName)]),
              Column(children: [
                Text('${store.streak}', style: Theme.of(context).textTheme.displaySmall),
                const Text('连续天数 🔥'),
              ]),
              Column(children: [
                Text('${store.total}', style: Theme.of(context).textTheme.displaySmall),
                const Text('累计次数'),
              ]),
            ])),
            box(Text(store.toNext == null
                ? '小植物已经开花啦 🌸 继续保持～'
                : '再活动 ${store.toNext} 次，小植物就会长大一点～')),
            box(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('最近 7 天', style: TextStyle(fontSize: 16)),
              const SizedBox(height: 12),
              SizedBox(
                height: 140,
                child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
                  for (var i = 0; i < 7; i++)
                    Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                      Text('${vals[i]}'),
                      const SizedBox(height: 4),
                      Container(
                          width: 22,
                          height: 6 + 80.0 * vals[i] / mx,
                          decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.primary,
                              borderRadius: BorderRadius.circular(6))),
                      const SizedBox(height: 4),
                      Text(wd[days[i].weekday - 1]),
                    ]),
                ]),
              ),
            ])),
            box(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('小徽章', style: TextStyle(fontSize: 16)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final b in badges)
                  Chip(
                      label: Text(b.$1),
                      backgroundColor: b.$2 ? Theme.of(context).colorScheme.primaryContainer : null),
              ]),
            ])),
          ]);
        },
      );
}
