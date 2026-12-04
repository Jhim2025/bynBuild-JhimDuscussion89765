import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:permission_handler/permission_handler.dart';

// يرسل رسائل الإشارة (SDP وICE) عبر الخادم إلى الطرف الآخر
typedef SignalSender = void Function(String to, Map<String, dynamic> data);

class IncomingCall {
  IncomingCall(this.from, this.video, this.offer);

  final String from;
  final bool video;
  final Map<String, dynamic> offer;
}

// مكالمة واحدة في كل مرة بين شخصين (صوت أو فيديو)
class CallController extends ChangeNotifier {
  CallController(this._send);

  final SignalSender _send;

  // خادم STUN عام من Google. قد لا يكفي على بعض شبكات الهاتف المحمول، ويلزم حينها خادم TURN
  static const List<Map<String, dynamic>> _iceServers = [
    {'urls': 'stun:stun.l.google.com:19302'},
  ];

  RTCPeerConnection? _pc;
  MediaStream? _local;
  String? _peerId;
  bool _video = false;
  bool _muted = false;
  bool _remoteSet = false;
  bool _disposed = false;
  bool _rendererReady = false;
  final List<RTCIceCandidate> _pendingIce = [];
  IncomingCall? _incoming;
  String _status = '';

  final RTCVideoRenderer localRenderer = RTCVideoRenderer();
  final RTCVideoRenderer remoteRenderer = RTCVideoRenderer();

  bool get inCall => _pc != null;
  bool get video => _video;
  bool get muted => _muted;
  String? get peerId => _peerId;
  IncomingCall? get incoming => _incoming;
  String get status => _status;

  void _setStatus(String text) {
    _status = text;
    if (!_disposed) notifyListeners();
  }

  Future<void> _initRenderers() async {
    if (_rendererReady) return;
    await localRenderer.initialize();
    await remoteRenderer.initialize();
    _rendererReady = true;
  }

  Future<void> _prepare(bool withVideo) async {
    await _initRenderers();
    final statuses = await [
      Permission.microphone,
      if (withVideo) Permission.camera,
    ].request();
    if (statuses.values.any((s) => !s.isGranted)) {
      throw Exception('permission denied');
    }

    final local = await navigator.mediaDevices.getUserMedia({
      'audio': true,
      'video': withVideo ? {'facingMode': 'user'} : false,
    });
    _local = local;
    localRenderer.srcObject = local;

    final pc = await createPeerConnection({'iceServers': _iceServers});
    _pc = pc;
    for (final track in local.getTracks()) {
      await pc.addTrack(track, local);
    }

    pc.onIceCandidate = (candidate) {
      final to = _peerId;
      if (to == null) return;
      _send(to, {
        'kind': 'ice',
        'candidate': candidate.candidate,
        'sdpMid': candidate.sdpMid,
        'sdpMLineIndex': candidate.sdpMLineIndex,
      });
    };
    pc.onTrack = (event) {
      if (event.streams.isNotEmpty) {
        remoteRenderer.srcObject = event.streams.first;
      }
      _setStatus('متصل');
    };
    pc.onConnectionState = (state) {
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateFailed) {
        _setStatus('تعذّر الاتصال المباشر بين الهاتفين.');
      }
    };
    notifyListeners();
  }

  Future<void> startCall(String to, bool withVideo) async {
    if (inCall || _incoming != null) return;
    _peerId = to;
    _video = withVideo;
    _muted = false;
    _remoteSet = false;
    _setStatus('جارٍ الاتصال…');
    try {
      await _prepare(withVideo);
      final offer = await _pc!.createOffer({});
      await _pc!.setLocalDescription(offer);
      _send(to, {'kind': 'offer', 'sdp': offer.sdp, 'type': offer.type, 'video': withVideo});
    } catch (_) {
      await _cleanup('تعذّر بدء المكالمة. تأكد من إذن الكاميرا والميكروفون.');
    }
  }

  // يُستدعى عند وصول رسالة إشارة من الخادم
  Future<void> handleSignal(String from, Map<String, dynamic> data) async {
    final kind = data['kind'] as String?;
    if (kind == 'offer') {
      if (inCall || _incoming != null) {
        _send(from, {'kind': 'reject', 'reason': 'busy'});
        return;
      }
      _incoming = IncomingCall(from, data['video'] == true, data);
      notifyListeners();
      return;
    }
    if (kind != 'reject' && from != _peerId) return;

    switch (kind) {
      case 'answer':
        await _applyAnswer(data);
        break;
      case 'ice':
        await _applyIce(data);
        break;
      case 'reject':
        await _cleanup('الطرف الآخر رفض المكالمة أو هو مشغول.');
        break;
      case 'hangup':
        await _cleanup('انتهت المكالمة.');
        break;
    }
  }

  Future<void> acceptCall() async {
    final call = _incoming;
    if (call == null) return;
    _incoming = null;
    _peerId = call.from;
    _video = call.video;
    _muted = false;
    _remoteSet = false;
    _setStatus('جارٍ الاتصال…');
    try {
      await _prepare(call.video);
      await _pc!.setRemoteDescription(
        RTCSessionDescription(call.offer['sdp'] as String, call.offer['type'] as String),
      );
      _remoteSet = true;
      await _flushIce();
      final answer = await _pc!.createAnswer({});
      await _pc!.setLocalDescription(answer);
      _send(call.from, {'kind': 'answer', 'sdp': answer.sdp, 'type': answer.type});
    } catch (_) {
      await _cleanup('تعذّر قبول المكالمة. تأكد من إذن الكاميرا والميكروفون.');
    }
  }

  void rejectCall() {
    final call = _incoming;
    if (call == null) return;
    _incoming = null;
    _send(call.from, {'kind': 'reject', 'reason': 'declined'});
    notifyListeners();
  }

  Future<void> _applyAnswer(Map<String, dynamic> data) async {
    final pc = _pc;
    if (pc == null) return;
    try {
      await pc.setRemoteDescription(
        RTCSessionDescription(data['sdp'] as String, data['type'] as String),
      );
      _remoteSet = true;
      await _flushIce();
    } catch (_) {
      await _cleanup('تعذّر إكمال الاتصال.');
    }
  }

  Future<void> _applyIce(Map<String, dynamic> data) async {
    final candidate = RTCIceCandidate(
      data['candidate'] as String?,
      data['sdpMid'] as String?,
      data['sdpMLineIndex'] as int?,
    );
    final pc = _pc;
    if (pc == null || !_remoteSet) {
      _pendingIce.add(candidate);
      return;
    }
    await pc.addCandidate(candidate);
  }

  Future<void> _flushIce() async {
    final pc = _pc;
    if (pc == null) return;
    for (final candidate in List<RTCIceCandidate>.from(_pendingIce)) {
      await pc.addCandidate(candidate);
    }
    _pendingIce.clear();
  }

  void toggleMute() {
    final local = _local;
    if (local == null) return;
    _muted = !_muted;
    for (final track in local.getAudioTracks()) {
      track.enabled = !_muted;
    }
    notifyListeners();
  }

  Future<void> hangup() async {
    final to = _peerId;
    if (to != null) _send(to, {'kind': 'hangup'});
    await _cleanup('أنهيت المكالمة.');
  }

  // يُستدعى عندما يغادر الطرف الآخر الغرفة
  void peerLeft(String id) {
    if (id == _peerId) {
      _cleanup('غادر الطرف الآخر المكالمة.');
    }
  }

  Future<void> _cleanup(String message) async {
    final pc = _pc;
    _pc = null;
    _peerId = null;
    _remoteSet = false;
    _pendingIce.clear();
    try {
      await pc?.close();
    } catch (_) {}

    final local = _local;
    _local = null;
    if (local != null) {
      for (final track in local.getTracks()) {
        track.stop();
      }
      await local.dispose();
    }
    if (_rendererReady) {
      localRenderer.srcObject = null;
      remoteRenderer.srcObject = null;
    }
    _setStatus(message);
  }

  @override
  void dispose() {
    _disposed = true;
    _cleanup('');
    if (_rendererReady) {
      localRenderer.dispose();
      remoteRenderer.dispose();
    }
    super.dispose();
  }
}
