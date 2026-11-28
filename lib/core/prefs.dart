import 'dart:convert';
import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';

class ApiKey {
  final String id, name, secret;
  final int created;
  int lastUsed;
  ApiKey(this.id, this.name, this.secret, this.created, [this.lastUsed = 0]);
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'secret': secret, 'created': created, 'lastUsed': lastUsed};
  factory ApiKey.fromJson(Map<String, dynamic> j) =>
      ApiKey(j['id'] as String, j['name'] as String, j['secret'] as String, j['created'] as int, (j['lastUsed'] as int?) ?? 0);
  String get masked => secret.length > 12 ? '${secret.substring(0, 11)}••••••••${secret.substring(secret.length - 4)}' : '••••';
}

class Prefs {
  Prefs(this.sp);
  final SharedPreferences sp;

  T _g<T>(String k, T d) => (sp.get(k) as T?) ?? d;
  void _s(String k, Object v) {
    if (v is int) {
      sp.setInt(k, v);
    } else if (v is bool) {
      sp.setBool(k, v);
    } else if (v is double) {
      sp.setDouble(k, v);
    } else {
      sp.setString(k, v as String);
    }
  }

  bool get onboarded => _g('onboarded', false);
  set onboarded(bool v) => _s('onboarded', v);
  bool get hwAutoConfigured => _g('hwAutoConfigured', false);
  set hwAutoConfigured(bool v) => _s('hwAutoConfigured', v);

  int get port => _g('port', 8080);
  set port(int v) => _s('port', v);
  bool get share => _g('share', true);
  set share(bool v) => _s('share', v);
  bool get requireKey => _g('requireKey', true);
  set requireKey(bool v) => _s('requireKey', v);
  bool get cors => _g('cors', true);
  set cors(bool v) => _s('cors', v);
  bool get keepBg => _g('keepBg', true);
  set keepBg(bool v) => _s('keepBg', v);
  bool get autoStart => _g('autoStart', false);
  set autoStart(bool v) => _s('autoStart', v);
  bool get lowBatt => _g('lowBatt', true);
  set lowBatt(bool v) => _s('lowBatt', v);
  int get lowBattPct => _g('lowBattPct', 15);
  set lowBattPct(int v) => _s('lowBattPct', v);
  bool get autoSwitch => _g('autoSwitch', true);
  set autoSwitch(bool v) => _s('autoSwitch', v);
  int get threads => _g('threads', (Platform.numberOfProcessors / 2).ceil().clamp(2, 8).toInt());
  set threads(int v) => _s('threads', v);
  int get ctx => _g('ctx', 4096);
  set ctx(int v) => _s('ctx', v);
  String get lastModel => _g('lastModel', '');
  set lastModel(String v) => _s('lastModel', v);
  String get theme => _g('theme', 'Carbon');
  set theme(String v) => _s('theme', v);
  String get hfToken => _g('hfToken', '');
  set hfToken(String v) => _s('hfToken', v);
  int get totalReq => _g('totalReq', 0);
  set totalReq(int v) => _s('totalReq', v);

  Map<String, dynamic> _json(String k) {
    final s = sp.getString(k);
    if (s == null) return {};
    try {
      return (jsonDecode(s) as Map).cast<String, dynamic>();
    } catch (_) {
      return {};
    }
  }

  List<dynamic> _jsonList(String k) {
    final s = sp.getString(k);
    if (s == null) return [];
    try {
      return jsonDecode(s) as List;
    } catch (_) {
      return [];
    }
  }

  // per-model config: {file: {id, ctx}}
  Map<String, dynamic> get modelCfg => _json('modelCfg');
  set modelCfg(Map<String, dynamic> v) => _s('modelCfg', jsonEncode(v));

  List<ApiKey> get keys => _jsonList('keys').map((e) => ApiKey.fromJson((e as Map).cast<String, dynamic>())).toList();
  set keys(List<ApiKey> v) => _s('keys', jsonEncode(v.map((e) => e.toJson()).toList()));

  List<dynamic> get logsRaw => _jsonList('logs');
  set logsRaw(List<dynamic> v) => _s('logs', jsonEncode(v));

  Map<String, dynamic> get hours => _json('hours');
  set hours(Map<String, dynamic> v) => _s('hours', jsonEncode(v));
}
