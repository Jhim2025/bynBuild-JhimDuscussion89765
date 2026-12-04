import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import '../call_controller.dart';

class CallScreen extends StatefulWidget {
  const CallScreen({super.key, required this.call});

  final CallController call;

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> {
  @override
  void initState() {
    super.initState();
    widget.call.addListener(_onChanged);
  }

  @override
  void dispose() {
    widget.call.removeListener(_onChanged);
    super.dispose();
  }

  // تُغلق شاشة المكالمة تلقائيًا عند انتهائها من أي طرف
  void _onChanged() {
    if (!widget.call.inCall && mounted) {
      Navigator.of(context).maybePop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final call = widget.call;
    return Scaffold(
      backgroundColor: Colors.black,
      body: ListenableBuilder(
        listenable: call,
        builder: (context, _) => Stack(
          children: [
            Positioned.fill(
              child: RTCVideoView(
                call.remoteRenderer,
                objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
              ),
            ),
            if (call.video)
              Positioned(
                top: 48,
                right: 16,
                width: 110,
                height: 150,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: RTCVideoView(call.localRenderer, mirror: true),
                ),
              ),
            Positioned(
              top: 56,
              left: 16,
              right: 16,
              child: Text(
                call.status,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 16),
              ),
            ),
            Positioned(
              bottom: 40,
              left: 0,
              right: 0,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton.filledTonal(
                    tooltip: call.muted ? 'تشغيل الميكروفون' : 'كتم الميكروفون',
                    icon: Icon(call.muted ? Icons.mic_off : Icons.mic),
                    onPressed: call.toggleMute,
                  ),
                  const SizedBox(width: 24),
                  IconButton.filled(
                    tooltip: 'إنهاء المكالمة',
                    style: IconButton.styleFrom(backgroundColor: Colors.red),
                    icon: const Icon(Icons.call_end, color: Colors.white),
                    onPressed: () => call.hangup(),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
