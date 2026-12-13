import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

final plugin = FlutterLocalNotificationsPlugin();

const tips = [
  '站起来走两分钟',
  '转转肩膀，伸个懒腰',
  '活动一下手腕和脚踝',
  '看看远处，让眼睛休息一下',
  '慢慢深呼吸三次',
  '喝口水，顺便动一动',
  '轻轻转转脖子（慢一点）',
];
const cheers = ['太棒了！身体会谢谢你 💚', '做得好，继续保持～', '又完成一次，真厉害！', '慢慢来，每一次都算数 🌱'];

const details = NotificationDetails(
  android: AndroidNotificationDetails('move_reminder', '活动提醒',
      channelDescription: '定时提醒活动身体',
      importance: Importance.high,
      priority: Priority.high),
);

Future<void> initNotifications() async {
  tzdata.initializeTimeZones();
  await plugin.initialize(const InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher')));
  await plugin
      .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>()
      ?.requestNotificationsPermission();
}

Future<void> schedule(int id, tz.TZDateTime when, String body) async {
  Future<void> go(AndroidScheduleMode mode) => plugin.zonedSchedule(
        id, '该活动一下啦 🌿', body, when, details,
        androidScheduleMode: mode,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: DateTimeComponents.time,
      );
  try {
    await go(AndroidScheduleMode.exactAllowWhileIdle);
  } catch (_) {
    await go(AndroidScheduleMode.inexactAllowWhileIdle);
  }
}

// 把"开始~结束、每隔N分钟"变成每天重复的一串提醒
Future<void> reschedule(bool enabled, int start, int end, int interval) async {
  await plugin.cancelAll();
  if (!enabled) return;
  final now = DateTime.now();
  final rnd = Random();
  var id = 1;
  for (var t = start; t <= end; t += interval) {
    var local = DateTime(now.year, now.month, now.day, t ~/ 60, t % 60);
    if (!local.isAfter(now)) local = local.add(const Duration(days: 1));
    final when = tz.TZDateTime.from(local, tz.UTC);
    final body = '${tips[rnd.nextInt(tips.length)]}（不舒服就先休息，不勉强）';
    await schedule(id++, when, body);
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initNotifications();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: '活动提醒',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(colorSchemeSeed: Colors.green, useMaterial3: true),
        home: const Home(),
      );
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  bool enabled = true;
  int interval = 30, start = 540, end = 1260, done = 0;
  final ctl = TextEditingController(text: '30');
  SharedPreferences? sp;

  String get today => DateTime.now().toIso8601String().substring(0, 10);
  String fmt(int m) =>
      '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';

  @override
  void initState() {
    super.initState();
    load();
  }

  void toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> load() async {
    sp = await SharedPreferences.getInstance();
    setState(() {
      enabled = sp!.getBool('enabled') ?? true;
      interval = sp!.getInt('interval') ?? 30;
      start = sp!.getInt('start') ?? 540;
      end = sp!.getInt('end') ?? 1260;
      done = sp!.getString('doneDate') == today ? (sp!.getInt('doneCount') ?? 0) : 0;
      ctl.text = '$interval';
    });
    await reschedule(enabled, start, end, interval);
  }

  Future<void> apply() async {
    final v = int.tryParse(ctl.text.trim());
    if (v == null || v < 5 || v > 600) return toast('间隔请填 5～600 分钟');
    if (end <= start) return toast('结束时间要晚于开始时间');
    if ((end - start) ~/ v + 1 > 200) return toast('提醒太密了，请把间隔调大一点');
    interval = v;
    await sp?.setBool('enabled', enabled);
    await sp?.setInt('interval', interval);
    await sp?.setInt('start', start);
    await sp?.setInt('end', end);
    await reschedule(enabled, start, end, interval);
    toast(enabled ? '已设置：${fmt(start)}～${fmt(end)}，每 $v 分钟提醒一次' : '提醒已关闭');
  }

  Future<void> pick(bool isStart) async {
    final cur = isStart ? start : end;
    final t = await showTimePicker(
        context: context,
        initialTime: TimeOfDay(hour: cur ~/ 60, minute: cur % 60));
    if (t == null) return;
    setState(() {
      if (isStart) {
        start = t.hour * 60 + t.minute;
      } else {
        end = t.hour * 60 + t.minute;
      }
    });
  }

  Future<void> markDone() async {
    setState(() => done++);
    await sp?.setString('doneDate', today);
    await sp?.setInt('doneCount', done);
    toast(cheers[Random().nextInt(cheers.length)]);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('活动提醒 🌿')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(children: [
              Text('今天已活动 $done 次',
                  style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 12),
              FilledButton.icon(
                  onPressed: markDone,
                  icon: const Icon(Icons.check),
                  label: const Text('我动了！')),
            ]),
          ),
        ),
        const SizedBox(height: 8),
        SwitchListTile(
            title: const Text('开启提醒'),
            value: enabled,
            onChanged: (v) => setState(() => enabled = v)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TextField(
            controller: ctl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
                labelText: '每隔多久提醒一次', suffixText: '分钟'),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Wrap(spacing: 8, children: [
            for (final m in [15, 30, 45, 60, 90])
              ActionChip(label: Text('$m 分钟'), onPressed: () => setState(() => ctl.text = '$m')),
          ]),
        ),
        ListTile(
            title: const Text('每天从几点开始'),
            trailing: Text(fmt(start)),
            onTap: () => pick(true)),
        ListTile(
            title: const Text('每天到几点结束'),
            trailing: Text(fmt(end)),
            onTap: () => pick(false)),
        const SizedBox(height: 8),
        FilledButton(onPressed: apply, child: const Text('保存并生效')),
        TextButton(
            onPressed: () => plugin.show(9999, '该活动一下啦 🌿', '这是一条测试提醒', details),
            child: const Text('发一条测试提醒')),
        const SizedBox(height: 16),
        const Text(
            '小提示：请在手机"设置 → 应用 → 活动提醒"里，把电池设为"不限制/允许后台运行"，并允许通知，否则系统可能会让提醒变晚或不响。',
            style: TextStyle(color: Colors.black54)),
      ]),
    );
  }
}
