import 'dart:io';

import 'package:altibbi/enum.dart';
import 'package:altibbi/service/api_service.dart';
import 'package:altibbi_example/waiting_room.dart';
import 'package:altibbi_example/chat.dart';
import 'package:csv/csv.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:open_filex/open_filex.dart';
import 'package:http/http.dart' as http;
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:altibbi/altibbi_theme.dart';
import 'package:altibbi/altibbi_chat.dart';

class Consultation extends StatefulWidget {
  const Consultation({Key? key}) : super(key: key);

  @override
  State<Consultation> createState() => _ConsultationState();
}

class _ConsultationState extends State<Consultation> {
  TextEditingController idController = TextEditingController();
  TextEditingController deleteIdController = TextEditingController();
  TextEditingController questionBody = TextEditingController();
  TextEditingController prescriptionID = TextEditingController();

  String? errorText = "";

  Medium selectedMedium = Medium.chat;
  ApiService apiService = ApiService();

  String? errorDeleteText = "";
  String? errorEmptyBody = "";

  String? path;

  Future<void> _selectImage() async {
    final ImageSource? source = await showDialog<ImageSource>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Select Image Source'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt),
              title: const Text('Camera'),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: const Text('Gallery'),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );

    if (source == null) return;

    if (source == ImageSource.camera) {
      final cameraStatus = await Permission.camera.status;
      if (!cameraStatus.isGranted) {
        final status = await Permission.camera.request();
        if (!status.isGranted) return;
      }
    }

    final ImagePicker picker = ImagePicker();
    final XFile? image = await picker.pickImage(source: source);

    if (image != null) {
      setState(() {
        path = image.path;
      });
    }
  }

  Future<void> _selectDocument() async {
    try {
      FilePickerResult? result = await FilePicker.platform.pickFiles(
        type: FileType.any,
        allowMultiple: false,
      );

      if (result != null && result.files.single.path != null) {
        final filePath = result.files.single.path!;
        setState(() {
          path = filePath;
        });
      }
    } catch (e) {
      setState(() {
        errorEmptyBody = "Error picking document: $e";
      });
    }
  }

  void getConsultation() async {
    if (idController.text.isEmpty) {
      setState(() {
        errorText = 'Please enter an ID';
      });
    } else {
      var consultation =
          await apiService.getConsultationInfo(int.parse(idController.text));
      print(
          "Consultation question For The ID ${idController.text} \n ${consultation.question}");
      setState(() {
        errorText = null;
      });
    }
  }
  void getPrescription() async {
    if (prescriptionID.text.isEmpty) {
      setState(() {
        errorText = 'Please enter an ID';
      });
    } else {
      final fileName = 'prescription${prescriptionID.text}.pdf';
      final tempDir = await getTemporaryDirectory();
      final savePath = '${tempDir.path}/$fileName';
      var prescriptionPath = await apiService.getPrescription(int.parse(prescriptionID.text),savePath);
    }
  }
  void deleteConsultation() async {
    if (deleteIdController.text.isEmpty) {
      setState(() {
        errorDeleteText = 'Please enter an ID';
      });
    } else {
      var value = await apiService
          .deleteConsultation(int.parse(deleteIdController.text));
      print(
          "delete Consultation with the id  ${deleteIdController.text}  status =  $value");
      setState(() {
        errorDeleteText = '';
      });
    }
  }

  void createConsultation() async {
    if (questionBody.text.isEmpty || questionBody.text.length < 15) {
      setState(() {
        errorEmptyBody = 'Please enter your question';
      });
    } else {
      var media;
      if (path != null) {
        media = await apiService.uploadMedia(File(path!));
      }
      try {
        var consultation = await apiService.createConsultation(
          question: questionBody.text,
          medium: selectedMedium,
          userID: 1, //Assigning consultation to User ID
          mediaIDs: media != null ? [media.id] : [] ,
        );


        if (consultation != null && consultation.pusherChannel != null ) {
          Navigator.push(
            context,
            MaterialPageRoute(
                builder: (context) => WaitingRoom(
                    pusherID: consultation.pusherChannel!,
                    id: consultation.id!,
                    pusherApiKey: consultation.pusherApiKey!)),
          );
        }
      } catch (error) {
        if (error is http.Response) {
          print(error.statusCode);
        }
      }
    }
  }

  void getLastConsultation() async {
    var consultation = await apiService.getLastConsultation();
    if (consultation != null) {
      print(
          "last Consultation question =${consultation.id} => ${consultation.question}");
      if (consultation.pusherChannel != null &&
          consultation.status != "closed") {
        const waitingStatuses = ['open', 'checking_medical_profile'];
        if (waitingStatuses.contains(consultation.status)) {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => WaitingRoom(
                pusherID: consultation.pusherChannel!,
                id: consultation.id!,
                pusherApiKey: consultation.pusherApiKey!,
              ),
            ),
          );
        } else {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (context) => const ChatScreen()),
          );
        }
      }
    }
  }
  void getConsultationList () async {
    var consultationList = await apiService.getConsultationList(page: 1, perPage: 30);
    print("Consultation List Length = ${consultationList.length}");
    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ConsultationListPage(consultations: consultationList),
      ),
    );
  }

  void getAiSupport() async {
    var lastConsultation = await apiService.getLastConsultation();
    if (lastConsultation == null || lastConsultation.id == null) {
      print("No consultation found");
      return;
    }
    final id = lastConsultation.id!;
    try {
      var predictSummary = await apiService.getPredictSummary(id);
      print("predictSummary= ${predictSummary.summary}");
    } catch (e) { print("predictSummary error: $e"); }
    try {
      var transcription = await apiService.getTranscription(id);
      print("transcription= ${transcription.transcript}");
    } catch (e) { print("transcription error: $e"); }
    try {
      var soap = await apiService.getSoapSummary(id);
      print("soap= ${soap.summary}");
    } catch (e) { print("soap error: $e"); }
    try {
      var predictSpecialty = await apiService.getPredictSpecialty(id);
      print("predictSpecialty= ${predictSpecialty[0].specialtyId}");
    } catch (e) { print("predictSpecialty error: $e"); }
  }

  void rateConsultation() async {
    var rated = await apiService.rateConsultation(226, 4);
    print("consultation rated : $rated");
  }

  Future<void> attachAsCSV(List<Map<String, String>> jsonData) async {
    try {
      final directory = await getApplicationDocumentsDirectory();
      final fileName =
          'attach-consultation-${DateTime.now().millisecondsSinceEpoch}.csv';
      final filePath = '${directory.path}/$fileName';

      List<List<String>> rows = [];
      if (jsonData.isNotEmpty) {
        rows.add(jsonData.first.keys.toList());
        for (var row in jsonData) {
          rows.add(row.values.toList());
        }
      }

      String csvContent = const ListToCsvConverter().convert(rows);
      final file = File(filePath);
      await file.writeAsString(csvContent, flush: true);
      await apiService.uploadMedia(file);
    } catch (e) {
      print("Failed to attach CSV: $e");
    }
  }

  Widget _buildSectionHeader(String title, IconData icon, ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: Row(
        children: [
          Icon(icon, color: theme.primaryColor),
          const SizedBox(width: 8),
          Text(
            title,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: theme.primaryColor,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionBtn(
      String title, IconData icon, VoidCallback onPressed, ThemeData theme) {
    return ElevatedButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 20),
      label: Text(
        title,
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        textAlign: TextAlign.center,
      ),
      style: ElevatedButton.styleFrom(
        backgroundColor: theme.primaryColor.withOpacity(0.1),
        foregroundColor: theme.primaryColor,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  Widget _buildActionRow({
    required TextEditingController controller,
    required String label,
    required String btnText,
    required IconData icon,
    required VoidCallback onPressed,
    String? errorText,
    required ThemeData theme,
    bool isDestructive = false,
  }) {
    Color btnColor = isDestructive ? Colors.red.shade600 : theme.primaryColor;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 2,
          child: TextField(
            controller: controller,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: label,
              errorText:
                  (errorText == null || errorText.isEmpty) ? null : errorText,
              isDense: true,
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          flex: 3,
          child: SizedBox(
            height: 48,
            child: ElevatedButton.icon(
              onPressed: onPressed,
              icon: Icon(icon, size: 18),
              label: Text(btnText),
              style: ElevatedButton.styleFrom(
                backgroundColor: btnColor,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    var altibbiTheme = AltibbiChat.theme;
    var theme = Theme.of(context).copyWith(
        primaryColor: altibbiTheme.primaryColor,
        scaffoldBackgroundColor: altibbiTheme.backgroundColor,
        colorScheme: ColorScheme.fromSwatch().copyWith(
          primary: altibbiTheme.primaryColor,
          secondary: altibbiTheme.primaryColor,
        ));

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: theme.primaryColor,
        title: const Text('Consultation',
            style: TextStyle(fontWeight: FontWeight.w600)),
        centerTitle: true,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          child: Padding(
            padding:
                const EdgeInsets.symmetric(horizontal: 16.0, vertical: 20.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Card(
                  elevation: 2,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16)),
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildSectionHeader('Create Consultation',
                            Icons.add_circle_outline, theme),
                        TextField(
                          controller: questionBody,
                          maxLines: 4,
                          decoration: InputDecoration(
                            errorText: (errorEmptyBody == null ||
                                    errorEmptyBody!.isEmpty)
                                ? null
                                : errorEmptyBody,
                            hintText: "What are your symptoms?",
                            filled: true,
                            fillColor: Colors.grey.shade50,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide:
                                  BorderSide(color: Colors.grey.shade300),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide:
                                  BorderSide(color: Colors.grey.shade300),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(
                                  color: theme.primaryColor, width: 2),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              flex: 2,
                              child: Container(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 12),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(12),
                                  border:
                                      Border.all(color: Colors.grey.shade300),
                                ),
                                child: DropdownButtonHideUnderline(
                                  child: DropdownButton<Medium>(
                                    isExpanded: true,
                                    value: selectedMedium,
                                    onChanged: (newValue) {
                                      setState(() {
                                        selectedMedium = newValue!;
                                      });
                                    },
                                    items: Medium.values
                                        .map<DropdownMenuItem<Medium>>((item) {
                                      return DropdownMenuItem<Medium>(
                                        value: item,
                                        child: Text(item
                                            .toString()
                                            .split('.')
                                            .last
                                            .toUpperCase()),
                                      );
                                    }).toList(),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            IconButton(
                              onPressed: _selectImage,
                              icon: Icon(Icons.camera_alt_outlined,
                                  color: theme.primaryColor),
                              tooltip: 'Attach Image',
                            ),
                            IconButton(
                              onPressed: _selectDocument,
                              icon: Icon(Icons.attach_file,
                                  color: theme.primaryColor),
                              tooltip: 'Attach Document',
                            ),
                          ],
                        ),
                        if (path != null) ...[
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              const Icon(Icons.check_circle,
                                  color: Colors.green, size: 16),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  "File attached: ${path!.split('/').last}",
                                  style: TextStyle(
                                      fontSize: 12,
                                      color: Colors.grey.shade700),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.close,
                                    size: 16, color: Colors.red),
                                onPressed: () => setState(() => path = null),
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(),
                              )
                            ],
                          )
                        ],
                        const SizedBox(height: 16),
                        ElevatedButton(
                          onPressed: createConsultation,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: theme.primaryColor,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                            minimumSize: const Size(double.infinity, 50),
                          ),
                          child: const Text("Submit Consultation",
                              style: TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 20),
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 2.5,
                  children: [
                    _buildActionBtn('Last Consultation', Icons.history,
                        getLastConsultation, theme),
                    _buildActionBtn('Consultation List', Icons.list_alt,
                        getConsultationList, theme),
                    _buildActionBtn('AI Support', Icons.smart_toy_outlined,
                        getAiSupport, theme),
                  ],
                ),
                const SizedBox(height: 20),
                Card(
                  elevation: 2,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16)),
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildSectionHeader(
                            'Management', Icons.settings_outlined, theme),
                        _buildActionRow(
                          controller: prescriptionID,
                          label: 'Prescription ID',
                          btnText: 'Download',
                          icon: Icons.download,
                          onPressed: getPrescription,
                          errorText: errorText,
                          theme: theme,
                        ),
                        const Divider(height: 32),
                        _buildActionRow(
                          controller: idController,
                          label: 'Consultation ID',
                          btnText: 'Get Info',
                          icon: Icons.search,
                          onPressed: getConsultation,
                          errorText: errorText,
                          theme: theme,
                        ),
                        const Divider(height: 32),
                        _buildActionRow(
                          controller: deleteIdController,
                          label: 'Consultation ID',
                          btnText: 'Delete',
                          icon: Icons.delete_outline,
                          isDestructive: true,
                          onPressed: deleteConsultation,
                          errorText: errorDeleteText,
                          theme: theme,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class ConsultationListPage extends StatelessWidget {
  final List consultations;

  const ConsultationListPage({Key? key, required this.consultations})
      : super(key: key);

  Color _statusColor(String? status) {
    switch (status) {
      case 'in_progress':
        return Colors.green;
      case 'closed':
        return Colors.grey;
      case 'checking_medical_profile':
        return Colors.orange;
      default:
        return Colors.blue;
    }
  }

  IconData _mediumIcon(String? medium) {
    switch (medium) {
      case 'video':
        return Icons.videocam_outlined;
      case 'gsm':
        return Icons.phone_outlined;
      default:
        return Icons.chat_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Consultations (${consultations.length})'),
        centerTitle: true,
      ),
      body: consultations.isEmpty
          ? const Center(child: Text('No consultations found'))
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: consultations.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (_, i) {
                final c = consultations[i];
                return Card(
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                  elevation: 1,
                  child: ListTile(
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            ConsultationDetailPage(consultation: c),
                      ),
                    ),
                    leading: CircleAvatar(
                      backgroundColor: _statusColor(c.status).withOpacity(0.15),
                      child: Icon(_mediumIcon(c.medium),
                          color: _statusColor(c.status)),
                    ),
                    title: Text(
                      c.question ?? '—',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Row(
                      children: [
                        Container(
                          margin: const EdgeInsets.only(top: 4),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: _statusColor(c.status).withOpacity(0.15),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            c.status ?? '—',
                            style: TextStyle(
                                fontSize: 11,
                                color: _statusColor(c.status),
                                fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                    trailing: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text('#${c.id}',
                            style: const TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 13)),
                        const SizedBox(height: 2),
                        Text(
                          c.createdAt?.split(' ').first ?? '',
                          style: const TextStyle(
                              fontSize: 11, color: Colors.grey),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}

class ConsultationDetailPage extends StatelessWidget {
  final dynamic consultation;

  const ConsultationDetailPage({Key? key, required this.consultation})
      : super(key: key);

  Widget _row(String label, String? value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 140,
            child: Text(label,
                style: const TextStyle(
                    fontWeight: FontWeight.w600, color: Colors.grey)),
          ),
          Expanded(
            child: Text(value ?? '—',
                style: const TextStyle(fontSize: 15)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = consultation;
    final hasDoctor = c.doctorName != null;

    return Scaffold(
      appBar: AppBar(
        title: Text('Consultation #${c.id}'),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (hasDoctor) ...[
              Card(
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 28,
                        backgroundImage: c.doctorAvatar != null
                            ? NetworkImage(c.doctorAvatar!)
                            : null,
                        child: c.doctorAvatar == null
                            ? const Icon(Icons.person, size: 28)
                            : null,
                      ),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(c.doctorName ?? '—',
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 16)),
                          if (c.doctorAverageRating != null)
                            Row(
                              children: [
                                const Icon(Icons.star,
                                    color: Colors.amber, size: 16),
                                const SizedBox(width: 4),
                                Text('${c.doctorAverageRating}',
                                    style:
                                        const TextStyle(fontSize: 13)),
                              ],
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],
            Card(
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Details',
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 16)),
                    const Divider(height: 20),
                    _row('Question', c.question),
                    _row('Status', c.status),
                    _row('Medium', c.medium),
                    _row('Created', c.createdAt),
                    _row('Accepted', c.acceptedAt),
                    _row('Updated', c.updatedAt),
                  ],
                ),
              ),
            ),
            if (c.recommendation != null) ...[
              const SizedBox(height: 16),
              Card(
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Recommendation',
                          style: TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 16)),
                      const Divider(height: 20),
                      Text(c.recommendation.toString()),
                    ],
                  ),
                ),
              ),
            ],
            if (c.chatHistory != null && c.chatHistory!.data != null) ...[
              const SizedBox(height: 16),
              Card(
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Chat History',
                          style: TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 16)),
                      const Divider(height: 20),
                      ...c.chatHistory!.data!.map<Widget>((msg) => Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                CircleAvatar(
                                  radius: 12,
                                  child: Text(
                                    msg.chatUserId?.substring(0, 1) ?? '?',
                                    style: const TextStyle(fontSize: 10),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(msg.chatUserId ?? '',
                                          style: const TextStyle(
                                              fontSize: 11,
                                              color: Colors.grey)),
                                      Text(msg.message ?? ''),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          )),
                    ],
                  ),
                ),
              ),
            ],
            if (c.status == 'in_progress' ||
                c.status == 'checking_medical_profile') ...[
              const SizedBox(height: 24),
              ElevatedButton.icon(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => WaitingRoom(
                      pusherID: c.pusherChannel!,
                      id: c.id!,
                      pusherApiKey: c.pusherApiKey!,
                    ),
                  ),
                ),
                icon: const Icon(Icons.play_arrow),
                label: const Text('Join Consultation'),
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(double.infinity, 50),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
