import 'package:altibbi/model/consultation.dart';
import 'package:altibbi/service/api_service.dart';
import 'package:flutter/cupertino.dart';
import 'dart:io';
import 'package:altibbi/altibbi_chat.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import "package:intl/intl.dart";
import "package:altibbi/altibbi_theme.dart";

class MyChannelHandler extends GroupChannelHandler {
  final Function(BaseMessage) onChannelMessageReceived;
  final Consultation consultation;

  MyChannelHandler({required this.consultation, required this.onChannelMessageReceived});
  @override
  Future<void> onMessageReceived(BaseChannel channel, BaseMessage message) async {
    if(message.message.isNotEmpty){
            onChannelMessageReceived(message);
    }
  }
  @override
  Future<void> onTypingStatusUpdated(BaseChannel channel) async {
    print("typing started from Dr side");
  }

  @override
  Future<void> onUserLeft(BaseChannel channel, User user) async {
    print("Chat finished");
  }
}

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  _ChatScreenState createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  List<BaseMessage> messages = [];

  final TextEditingController _textEditingController = TextEditingController();
  late Map channelUrl = {};
  late GroupChannel groupChannels;

  var consultation;

  TextEditingController messageController = TextEditingController();

  @override
  void initState() {
    super.initState();
    initializeSendbird();
  }

  void _scrollToBottom() {
    // Delay the scroll animation to allow the list to update
    Future.delayed(const Duration(milliseconds: 100), () {
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    });
  }

  Future<void> initializeSendbird() async {
    consultation = await ApiService().getLastConsultation();
    try {
      AltibbiChat().init(consultation: consultation);
    } catch (e){
    }
    try{
      MyChannelHandler channelHandler = MyChannelHandler(
          onChannelMessageReceived: (BaseMessage message) {
            setState(() {
              messages.add(message);
              _scrollToBottom();
            });
          },
          consultation: consultation
      );
      AltibbiChat().addChannelHandler('myChannelHandler', channelHandler);
    }catch(e){
    }

    try{
      PreviousMessageListQuery previousMessageListQuery = PreviousMessageListQuery(channelType: ChannelType.group,
          channelUrl: "channel_${consultation.chatConfig!.groupId!}");
      previousMessageListQuery.limit = 200;
      var messages = await previousMessageListQuery.next();
      while (messages.isNotEmpty) {
        messages.addAll(messages);
        messages = await previousMessageListQuery.next();
      }
    }catch(e){
    }

  }

  Future<void> _sendMessage(String message) async {

    try{
      GroupChannel groupChannels = await AltibbiChat().getGroupChannel(consultation);
      var msg = groupChannels.sendUserMessage(UserMessageCreateParams(message: message));
      setState(() {
        messages.add(msg);
        _textEditingController.clear();
      });
      if(messages.length >5){
        _scrollToBottom();
      }
    }catch(e){
    }

    try{
      PreviousMessageListQuery previousMessageListQuery = PreviousMessageListQuery(channelType: ChannelType.group,
          channelUrl: "channel_${consultation.chatConfig!.groupId!}");
      previousMessageListQuery.limit = 200;
      var messages = await previousMessageListQuery.next();
      while (messages.isNotEmpty) {
        messages.addAll(messages);
        messages = await previousMessageListQuery.next();
      }


    }catch(e){
    }
  }

  String? path;

  Future<void> _selectImage() async {
    final cameraStatus = await Permission.camera.status;
    if (!cameraStatus.isGranted) {
      final status = await Permission.camera.request();
      if (!status.isGranted) return;
    }

    final ImagePicker picker = ImagePicker();
    final XFile? image = await picker.pickImage(source: ImageSource.camera);

    if (image != null) {
      setState(() {
        path = image.path;
      });
      if (path != null) {
        var media = await ApiService().uploadMedia(File(path!));
        _sendMessage(media.url.toString());
      }
    }
  }



  final ScrollController _scrollController = ScrollController();

  @override
  Widget build(BuildContext context) {
    var altibbiTheme = AltibbiChat.theme;
    return Scaffold(
      backgroundColor: Colors.white,
      appBar:
      AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        automaticallyImplyLeading: false,
        titleSpacing: 16,
        title: Row(
          children: [
            CircleAvatar(
              radius: 20,
              backgroundColor: Colors.grey[200],
              backgroundImage: consultation?.doctorAvatar != null
                  ? NetworkImage(consultation!.doctorAvatar!)
                  : const NetworkImage('https://via.placeholder.com/150'),
            ),

            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'CONSULTATION WITH',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: Colors.grey,
                    ),
                  ),
                  Text(
                    consultation?.doctorName ?? 'البروفيسور',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Colors.black,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert, color: Colors.grey),
            onSelected: (value) async {
              if (value == 'cancel') {
                final confirm = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Cancel Consultation'),
                    content: const Text('Are you sure you want to cancel this consultation?'),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('No'),
                      ),
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('Yes', style: TextStyle(color: Colors.red)),
                      ),
                    ],
                  ),
                );
                if (confirm == true && consultation != null) {
                  await ApiService().cancelConsultation(consultation.id);
                  if (mounted) {
                    Navigator.of(context).popUntil((route) => route.isFirst);
                  }
                }
              }
            },
            itemBuilder: (context) => [
              const PopupMenuItem(value: 'cancel', child: Text('Cancel Consultation', style: TextStyle(color: Colors.red))),
            ],
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, thickness: 0.5, color: Colors.grey[300]),
        ),
      ),

      body: Column(
        children: [
          Expanded(
            child: FutureBuilder(
              future: Future.delayed(const Duration(milliseconds: 500)),
              builder: (context, snapshot) {
                return ListView.builder(
                  controller: _scrollController,
                  itemCount: messages.length,
                  itemBuilder: (context, index) {
                    var message = messages[index];
                    final isSentMessage = consultation.chatConfig!.chatUserId! == message.sender!.userId;
                    if (message.message.isNotEmpty) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6.0, horizontal: 18),
                        child: Row(
                          mainAxisAlignment: isSentMessage ? MainAxisAlignment.end : MainAxisAlignment.start,
                          children: [
                            Flexible(
                              child: Container(
                                constraints: BoxConstraints(
                                  maxWidth: MediaQuery.of(context).size.width * 0.70,
                                ),
                                padding: const EdgeInsets.all(10.0),
                                decoration: BoxDecoration(

                                  color: isSentMessage
                                      ? altibbiTheme.primaryColor
                                      : altibbiTheme.backgroundColor,
                                  borderRadius: BorderRadius.circular(12.0),
                                  border: Border.all(
                                    color: isSentMessage ? Colors.transparent : Colors.black12,
                                    width: isSentMessage ? 0 : 1.0,
                                  ),
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      message.message,
                                      style: TextStyle(
                                        fontSize: 15.0,
                                        color: isSentMessage ? Colors.white : Colors.black87,
                                        fontWeight: FontWeight.normal,



                                      ),
                                    ),
                                    const SizedBox(height: 4.0),
                                    Text(
                                      DateFormat('h:mm a').format(
                                          DateTime.fromMillisecondsSinceEpoch(
                                              message.createdAt)),
                                      style: TextStyle(
                                        fontSize: 12.0,
                                        color: isSentMessage
                                            ? altibbiTheme
                                                .sentMessageTextStyle.color
                                                ?.withOpacity(0.7)
                                            : altibbiTheme
                                                .receivedMessageTextStyle.color
                                                ?.withOpacity(0.5),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),                          ],
                        ),
                      );
                    } else {
                      return const SizedBox.shrink();
                    }
                  },
                );
              },
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 33.0),
            color: Colors.white,
            child: Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.camera_alt),
                  onPressed: _selectImage,
                ),
                // const SizedBox(width: 8.0),

                Expanded(
                  child: TextField(
                    controller: _textEditingController,
                    style: altibbiTheme.inputTextStyle,
                    decoration: InputDecoration(
                      hintText: 'Type a message...',
                      hintStyle: const TextStyle(color: Colors.grey),
                      filled: true,
                      fillColor: altibbiTheme.inputFillColor,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 10.0),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(30.0),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    onChanged: (String text) async {
                      try {
                        GroupChannel groupChannels = await AltibbiChat().getGroupChannel(consultation);
                        groupChannels.startTyping();
                      } catch (e) {
                      }
                    },
                  ),
                ),
                const SizedBox(width: 8.0),

                Container(
                  decoration: BoxDecoration(
                    color: altibbiTheme.primaryColor,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: TextButton(
                    onPressed: () async {
                      if (_textEditingController.text.trim().isNotEmpty) {
                        _sendMessage(_textEditingController.text);
                        _textEditingController.clear();
                      }
                    },
                    child: Text(
                      'Send',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.normal,
                        fontSize: 15,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          )        ],
      ),
    );
  }
}
