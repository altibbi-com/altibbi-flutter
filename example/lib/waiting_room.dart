import 'dart:async';
import 'dart:convert';
import 'package:altibbi/pusher.dart';
import 'package:altibbi/service/api_service.dart';
import 'package:altibbi_example/video.dart';
import 'package:flutter/material.dart';

import 'chat.dart';
import 'model.dart';

class WaitingRoom extends StatefulWidget {
  final String pusherID;
  final int id;
  final String pusherApiKey;

  const WaitingRoom({required this.pusherID , required this.id , required this.pusherApiKey});

  @override
  _WaitingRoomState createState() => _WaitingRoomState();
}

class _WaitingRoomState extends State<WaitingRoom> {
  ApiService apiService = ApiService();
  Timer? _statusTimer;
  bool _navigating = false;
  bool _chatReady = false;

  @override
  void initState() {
    super.initState();
    initPusher();
    _startStatusPolling();
  }

  @override
  void dispose() {
    _statusTimer?.cancel();
    super.dispose();
  }

  void _startStatusPolling() {
    _statusTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      _checkConsultationStatus();
    });
  }

  void _checkConsultationStatus() async {
    if (_navigating) return;
    try {
      final consultation = await apiService.getConsultationInfo(widget.id);
      final status = consultation.status;
      final isWaiting = status == 'new' || status == 'open' || status == 'checking_medical_profile';
      if (!isWaiting && status != 'closed') {
        await _navigateByMedium(consultation);
      } else if (_chatReady && !isWaiting && status != 'closed') {
        await _navigateByMedium(consultation);
      }
    } catch (e) {
      print('Status poll error: $e');
    }
  }

  Future<void> _navigateByMedium(consultation) async {
    if (_navigating || !mounted) return;
    _navigating = true;
    _statusTimer?.cancel();

    final medium = consultation.medium;
    if (medium == 'chat') {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (context) => const ChatScreen()),
      );
    } else if (medium == 'video' && consultation.videoConfig != null) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (context) => VideoPage(
            consultationID: widget.id,
            voip: false,
            apikey: consultation.videoConfig!.apiKey!,
            token: consultation.videoConfig!.token!,
            callID: consultation.videoConfig!.callId!,
          ),
        ),
      );
    } else if (medium == 'voip' && consultation.voipConfig != null) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (context) => VideoPage(
            consultationID: widget.id,
            voip: true,
            apikey: consultation.voipConfig!.apiKey!,
            token: consultation.voipConfig!.token!,
            callID: consultation.voipConfig!.callId!,
          ),
        ),
      );
    } else {
      _navigating = false;
    }
  }

  void initPusher () {
    Pusher().init(onEvent:onEvent ,channelName: widget.pusherID , apiKey: widget.pusherApiKey);
  }

  void onEvent(event) async {
    print("event Name = " + event.eventName);
    if(event != null && event.eventName == "subscription_succeeded"){
      print("event Name = " + event.eventName);
      print(event);
    }else if(event != null && event.eventName == "call-status"){
      print("event Name = " + event.eventName);
      print(event);
    }else if (event != null && event.eventName == "video-conference-ready"){
      if (_navigating || !mounted) return;
      _navigating = true;
      _statusTimer?.cancel();
      VideoData data = VideoData.fromJson(jsonDecode(event.data));
      Navigator.pushReplacement(
        context,
          MaterialPageRoute(builder: (context) =>
              VideoPage(
                consultationID: widget.id,
                voip: false,
                apikey: data.apiKey!,
                token: data.token!,
                callID: data.callId!,
              )),
      );
    }else if (event != null && event.eventName == "voip-conference-ready"){
      if (_navigating || !mounted) return;
      _navigating = true;
      _statusTimer?.cancel();
      VideoData data = VideoData.fromJson(jsonDecode(event.data));
      print("event.data");
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (context) =>
            VideoPage(
              consultationID: widget.id,
              voip: true,
              apikey: data.apiKey!,
              token: data.token!,
              callID: data.callId!,
            )),
      );
    }else if (event != null && event.eventName == "chat-conference-ready"){
      print("event.data");
      try {
        final consultation = await apiService.getConsultationInfo(widget.id);
        final status = consultation.status;
        final isWaiting = status == 'new' || status == 'open' || status == 'checking_medical_profile';
        if (isWaiting) {
          _chatReady = true;
        } else {
          await _navigateByMedium(consultation);
        }
      } catch (e) {
        _chatReady = true;
      }
    }
  }

  void cancelConsultation () async {
    try {
      final consultation = await apiService.getConsultationInfo(widget.id);
      final status = consultation.status;
      if (status == 'closed' || status == 'finished' || status == 'in_progress') {
        Navigator.pop(context);
        return;
      }
      final cancelValue = await apiService.cancelConsultation(widget.id);
      if (cancelValue == true) Navigator.pop(context);
    } catch (e) {
      Navigator.pop(context);
    }
  }
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 20.0),
          child: Column(
            children: [
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const SizedBox(
                      height: 60,
                      width: 60,
                      child: CircularProgressIndicator(
                        strokeWidth: 3,
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.blueAccent),
                      ),
                    ),
                    const SizedBox(height: 40),

                    const Text(
                      "Waiting for Doctor",
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF2D2D2D),
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),

                    const Text(
                      "Please stay on this screen. A doctor\nwill join the consultation shortly.",
                      style: TextStyle(
                        fontSize: 16,
                        color: Colors.grey,
                        height: 1.5,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),

              SizedBox(
                width: double.infinity,
                height: 55,
                child: ElevatedButton(
                  onPressed: cancelConsultation,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFE94444),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    "Cancel Consultation",
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}