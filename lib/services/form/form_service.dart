import 'package:dio/dio.dart';
import 'dart:io';
import '../auth/session_guard.dart';
import '../storage/session_files.dart';
import '../../models/auth/auth_model.dart';
import 'package:mobile_frontend/models/form/form_model.dart';

class FormService {
  final Dio _dio;
  final SessionFiles _files;
  final SessionSnapshot? _session;
  FormService(this._dio, this._files, this._session);

  Future<List<FormSubmissionResponse>> getMyForms() async {
    final response = await _dio.get('/worker/forms');
    return (response.data as List)
        .map((x) => FormSubmissionResponse.fromJson(x))
        .toList();
  }

  Future<FormSubmissionResponse> updateValues(
    int submissionId,
    List<FormFieldValueDto> values,
  ) async {
    final response = await _dio.put(
      '/worker/forms/$submissionId/values',
      data: values.map((v) => v.toJson()).toList(),
    );
    return FormSubmissionResponse.fromJson(response.data);
  }

  Future<FormSubmissionResponse> submitForm(int submissionId) async {
    final response = await _dio.post('/worker/forms/$submissionId/submit');
    return FormSubmissionResponse.fromJson(response.data);
  }

  Future<FormSubmissionResponse> uploadFile(
    int submissionId,
    int fieldId,
    File file,
  ) async {
    String fileName = file.path.split('/').last;
    FormData formData = FormData.fromMap({
      "file": await MultipartFile.fromFile(file.path, filename: fileName),
    });

    final response = await _dio.post(
      '/worker/forms/$submissionId/fields/$fieldId/file',
      data: formData,
      options: Options(contentType: 'multipart/form-data'),
    );
    return FormSubmissionResponse.fromJson(response.data);
  }

  Future<String> downloadPdf(int submissionId, String formTitle) async {
    final session = _session;
    if (session == null) throw const InvalidSession();
    _files.guard.requireCurrent(session);
    final response = await _dio.get<List<int>>('/worker/forms/$submissionId/pdf',
      queryParameters: {'t': DateTime.now().millisecondsSinceEpoch},
      options: Options(responseType: ResponseType.bytes,
        headers: {'Cache-Control': 'no-cache', 'Pragma': 'no-cache'}));
    _files.guard.requireCurrent(session);
    final bytes = response.data;
    if (bytes == null || bytes.isEmpty) throw StateError('PDF unavailable');
    return _files.writePdf(session, bytes);
  }
}
