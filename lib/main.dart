import 'dart:io';
import 'package:amplify_auth_cognito/amplify_auth_cognito.dart';
import 'package:amplify_authenticator/amplify_authenticator.dart';
import 'package:amplify_flutter/amplify_flutter.dart';
import 'package:amplify_storage_s3/amplify_storage_s3.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'amplifyconfiguration.dart';

// App's navigation router
final _router = GoRouter(
  routes: [
    GoRoute(
      path: '/',
      builder: (context, state) => const HomeScreen(),
    ),
  ],
);


void main() {
  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  @override
  void initState() {
    super.initState();
    _configureAmplify();
  }

  // Configures Amplify and adds the Auth and Storage plugins
  Future<void> _configureAmplify() async {
    try {
      final auth = AmplifyAuthCognito();
      final storage = AmplifyStorageS3();
      await Amplify.addPlugins([auth, storage]);

      // Configure Amplify
      await Amplify.configure(amplifyconfig);
      safePrint('Amplify configured successfully');
    } on Exception catch (e) {
      safePrint('Error configuring Amplify: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    // Use Authenticator widget to handle sign-in and sign-up
    return Authenticator(
      child: MaterialApp.router(
        routerConfig: _router,
        debugShowCheckedModeBanner: false,
        builder: Authenticator.builder(),
        theme: ThemeData.light(useMaterial3: true),
        darkTheme: ThemeData.dark(useMaterial3: true),
      ),
    );
  }
}


class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  // State variables
  String? _username;
  bool _isLoading = false;
  List<StorageItem> _storageItems = [];

  @override
  void initState() {
    super.initState();
    _fetchCurrentUserAndFiles();
  }

  // Fetch the current user's username and list their uploaded files
  Future<void> _fetchCurrentUserAndFiles() async {
    setState(() { _isLoading = true; });
    try {
      final currentUser = await Amplify.Auth.getCurrentUser();
      await _listFiles();
      setState(() {
        _username = currentUser.username;
        _isLoading = false;
      });
    } on AuthException catch (e) {
      safePrint('Could not fetch user: ${e.message}');
      setState(() { _isLoading = false; });
    }
  }

  // Pick a file from the device
  Future<File?> _pickFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['jpg', 'png', 'txt', 'pdf'],
    );
    if (result == null || result.files.single.path == null) {
      return null;
    }
    return File(result.files.single.path!);
  }

  // Upload the selected file to S3
  Future<void> _uploadFile() async {
    final file = await _pickFile();
    if (file == null) return;

    final key = 'uploads/${DateTime.now().toIso8601String()}_${file.path.split('/').last}';

    try {
      setState(() { _isLoading = true; });
      await Amplify.Storage.uploadFile(
        localFile: AWSFile.fromPath(file.path),
        key: key,
        onProgress: (progress) {
          safePrint('Fraction completed: ${progress.fractionCompleted}');
        },
      );
      // After upload, refresh the file list
      await _listFiles();
    } on StorageException catch (e) {
      safePrint('Error uploading file: ${e.message}');
    } finally {
      setState(() { _isLoading = false; });
    }
  }

  // List files from the S3 bucket
  Future<void> _listFiles() async {
    setState(() { _isLoading = true; });
    try {
      final result = await Amplify.Storage.list();
      setState(() {
        _storageItems = result.items;
      });
    } on StorageException catch (e) {
      safePrint('Error listing files: ${e.message}');
    } finally {
      setState(() { _isLoading = false; });
    }
  }

  // Sign out the current user
  Future<void> _signOut() async {
    final result = await Amplify.Auth.signOut();
    if (result is CognitoCompleteSignOut) {
      safePrint('Sign out completed successfully');
    } else if (result is CognitoFailedSignOut) {
      safePrint('Error signing out: ${result.exception.message}');
    }
  }


  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('My Files'),
        actions: [
          IconButton(
            onPressed: _signOut,
            tooltip: 'Sign Out',
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: Stack(
        children: [
          Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16.0),
                child: Text(
                  'Welcome, ${_username ?? 'friend'}!',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ),
              Expanded(
                child: _storageItems.isEmpty
                    ? const Center(child: Text('No files found. Upload one!'))
                    : ListView.builder(
                        itemCount: _storageItems.length,
                        itemBuilder: (context, index) {
                          final item = _storageItems[index];
                          return Card(
                            child: ListTile(
                              leading: const Icon(Icons.description),
                              title: Text(item.key.replaceFirst('uploads/', '')),
                              subtitle: Text('Size: ${(item.size! / 1024).toStringAsFixed(2)} KB'),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
          if (_isLoading)
            const Center(
              child: CircularProgressIndicator(),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _uploadFile,
        tooltip: 'Upload File',
        child: const Icon(Icons.add),
      ),
    );
  }
}