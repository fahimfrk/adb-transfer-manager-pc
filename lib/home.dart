import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

// ============================================================================
// UI DATA MODELS
// ============================================================================

class DeviceItem {
  final String serial;
  final String status; // e.g., 'device', 'unauthorized', 'offline'

  const DeviceItem({required this.serial, required this.status});

  @override
  String toString() => '$serial ($status)';
}

class FileNode {
  final String name;
  final String fullPath;
  final bool isDirectory;
  final String sizeLabel;

  const FileNode({
    required this.name,
    required this.fullPath,
    required this.isDirectory,
    this.sizeLabel = '',
  });
}

// ============================================================================
// MAIN DUAL-PANE FILE MANAGER SCREEN
// ============================================================================

class FileManagerScreen extends StatefulWidget {
  const FileManagerScreen({super.key});

  @override
  State<FileManagerScreen> createState() => _FileManagerScreenState();
}

class _FileManagerScreenState extends State<FileManagerScreen> {
  // --- Device State ---
  final List<DeviceItem> _devices = [];
  DeviceItem? _selectedDevice;

  // --- PC Pane State ---
  String _pcCurrentPath = '';
  final List<FileNode> _pcFiles = [];
  FileNode? _selectedPcItem;

  // --- Phone Pane State ---
  String _phoneCurrentPath = '/sdcard';
  final List<FileNode> _phoneFiles = [];
  FileNode? _selectedPhoneItem;

  // --- Transfer & Status Bar State ---
  bool _isTransferring = false;
  double?
  _transferProgress; // 0.0 to 1.0 for determinate, null for indeterminate
  double _detectedSpeedMbPerSec = 25.0; // Self-calibrates after each transfer
  String _statusMessage = 'Ready';

  @override
  void initState() {
    super.initState();

    // Resolve the user's home folder on Windows ('USERPROFILE') or Linux/macOS ('HOME')
    String initialPcPath =
        Platform.environment['USERPROFILE'] ??
        Platform.environment['HOME'] ??
        Directory.current.path;

    // Kick off both async tasks without blocking the first UI frame
    _onNavigatePc(initialPcPath);
    _onRefreshDevices();
  }

  // ==========================================================================
  // BACKEND HOOKS
  // ==========================================================================

  Future<void> _onRefreshDevices() async {
    setState(() {
      _statusMessage = 'Scanning...';
      _devices.clear();
    });

    try {
      // 1. Run "adb devices" in the background
      ProcessResult result = await Process.run('adb', ['devices']);

      // 2. Get the text output and split it line by line
      String text = result.stdout.toString();
      List<String> lines = text.split('\n');

      // 3. Loop through each line (skip line 0, which is just a title header)
      for (int i = 1; i < lines.length; i++) {
        String line = lines[i].trim();
        if (line.isEmpty) continue;

        // Split the line by tab (ADB separates serial and status with a tab)
        List<String> parts = line.split('\t');
        if (parts.length == 2) {
          String serial = parts[0];
          String status = parts[1];
          _devices.add(DeviceItem(serial: serial, status: status));
        }
      }

      // 4. Select the first device if one was found, and refresh the UI
      setState(() {
        if (_devices.isNotEmpty) {
          _selectedDevice = _devices.first;
          _statusMessage = 'Connected: ${_selectedDevice!.serial}';
        } else {
          _selectedDevice = null;
          _phoneFiles.clear();
          _selectedPhoneItem = null;
          _statusMessage = 'No devices found';
        }
      });

      // 5. Automatically load the phone's storage once an authorized device is connected
      if (_selectedDevice != null && _selectedDevice!.status == 'device') {
        await _onNavigatePhone(_phoneCurrentPath);
      }
    } catch (e) {
      setState(() {
        _statusMessage = 'ADB not found or failed to run: $e';
      });
    }
  }

  Future<void> _onNavigatePc(String targetPath) async {
    Directory folder = Directory(targetPath);

    if (!folder.existsSync()) {
      setState(() => _statusMessage = 'Folder not found');
      return;
    }

    try {
      List<FileSystemEntity> allItems = folder.listSync();

      setState(() {
        _pcCurrentPath = folder.path;
        _pcFiles.clear();
        _selectedPcItem = null;

        for (FileSystemEntity item in allItems) {
          String name = item.path.split(Platform.pathSeparator).last;

          // Skip hidden files/folders that start with a dot
          if (name.startsWith('.')) continue;

          if (item is Directory) {
            _pcFiles.add(
              FileNode(name: name, fullPath: item.path, isDirectory: true),
            );
          } else if (item is File) {
            int bytes = item.lengthSync();
            _pcFiles.add(
              FileNode(
                name: name,
                fullPath: item.path,
                isDirectory: false,
                sizeLabel: '${(bytes / 1024).toStringAsFixed(1)} KB',
              ),
            );
          }
        }

        // Sort folders to the top, then sort alphabetically
        _pcFiles.sort((FileNode a, FileNode b) {
          if (a.isDirectory != b.isDirectory) return a.isDirectory ? -1 : 1;
          return a.name.toLowerCase().compareTo(b.name.toLowerCase());
        });
      });
    } catch (e) {
      setState(() => _statusMessage = 'Cannot open folder: $e');
    }
  }

  Future<void> _onNavigatePhone(String targetPath) async {
    if (_selectedDevice == null || _selectedDevice!.status != 'device') {
      return;
    }

    String serial = _selectedDevice!.serial;

    try {
      // Add a trailing slash when querying so Android's `ls` follows the `/sdcard` symlink
      String queryPath = targetPath.endsWith('/') ? targetPath : '$targetPath/';

      ProcessResult result = await Process.run('adb', [
        '-s',
        serial,
        'shell',
        'ls',
        '-p',
        "'$queryPath'",
      ]);

      if (result.exitCode != 0) {
        setState(() => _statusMessage = 'Phone error: ${result.stderr}');
        return;
      }

      String output = result.stdout.toString();
      List<String> lines = output.split('\n');

      setState(() {
        _phoneCurrentPath = targetPath;
        _phoneFiles.clear();
        _selectedPhoneItem = null;

        for (String rawLine in lines) {
          String name = rawLine.trim();

          // Skip blank lines and hidden files starting with a dot
          if (name.isEmpty || name.startsWith('.')) continue;

          // Check if it ends with "/" (meaning it is a folder)
          bool isFolder = name.endsWith('/');

          // Remove the trailing "/" from the display name if it is a folder
          if (isFolder) {
            name = name.substring(0, name.length - 1);
          }

          // Build the full path on Android (always uses '/')
          String fullPath = targetPath == '/' ? '/$name' : '$targetPath/$name';

          _phoneFiles.add(
            FileNode(name: name, fullPath: fullPath, isDirectory: isFolder),
          );
        }

        // Sort folders to the top, then sort alphabetically
        _phoneFiles.sort((FileNode a, FileNode b) {
          if (a.isDirectory != b.isDirectory) return a.isDirectory ? -1 : 1;
          return a.name.toLowerCase().compareTo(b.name.toLowerCase());
        });
      });
    } catch (e) {
      setState(() => _statusMessage = 'Phone navigation failed: $e');
    }
  }

  Future<void> _runAdbTransferWithProgress({
    required List<String> adbArgs,
    required String fileName,
    required int totalBytes,
    required String actionVerb,
  }) async {
    double totalMb = totalBytes / (1024 * 1024);
    double estimatedTransferredMb = 0.0;

    setState(() {
      _isTransferring = true;
      _transferProgress = 0.0;
      _statusMessage = '$actionVerb $fileName...';
    });

    Stopwatch stopwatch = Stopwatch()..start();

    // Update the progress bar every 100ms (0.1 seconds) using the detected speed
    Timer progressTimer = Timer.periodic(const Duration(milliseconds: 100), (
      Timer timer,
    ) {
      if (!mounted || totalMb <= 0) return;

      // Increment transferred MB by (speed * 0.1s)
      estimatedTransferredMb += _detectedSpeedMbPerSec * 0.1;

      // Cap at 95% until ADB finishes so it never reaches 100% early
      double maxBeforeDone = totalMb * 0.95;
      if (estimatedTransferredMb > maxBeforeDone) {
        estimatedTransferredMb = maxBeforeDone;
      }

      double progress = estimatedTransferredMb / totalMb;
      int percent = (progress * 100).round();

      setState(() {
        _transferProgress = progress;
        _statusMessage =
            '$actionVerb $fileName: $percent% '
            '(${estimatedTransferredMb.toStringAsFixed(1)} / ${totalMb.toStringAsFixed(1)} MB) '
            '• ~${_detectedSpeedMbPerSec.toStringAsFixed(1)} MB/s';
      });
    });

    try {
      // Run the ADB transfer in the background
      ProcessResult result = await Process.run('adb', adbArgs);

      progressTimer.cancel();
      stopwatch.stop();

      // Calculate the real speed from this transfer to calibrate future transfers
      double elapsedSeconds = stopwatch.elapsedMilliseconds / 1000.0;
      if (result.exitCode == 0 && totalMb > 0.5 && elapsedSeconds > 0.1) {
        _detectedSpeedMbPerSec = totalMb / elapsedSeconds;
      }

      setState(() {
        _isTransferring = false;
        _transferProgress = result.exitCode == 0 ? 1.0 : 0.0;

        if (result.exitCode == 0) {
          _statusMessage =
              'Completed $fileName (${totalMb.toStringAsFixed(1)} MB @ ${_detectedSpeedMbPerSec.toStringAsFixed(1)} MB/s)';
        } else {
          _statusMessage = 'Transfer failed: ${result.stderr}';
        }
      });
    } catch (e) {
      progressTimer.cancel();
      stopwatch.stop();
      setState(() {
        _isTransferring = false;
        _transferProgress = 0.0;
        _statusMessage = 'Transfer error: $e';
      });
    }
  }

  Future<void> _onSendToPhone() async {
    if (_selectedDevice == null || _selectedPcItem == null || _isTransferring) {
      return;
    }

    String serial = _selectedDevice!.serial;
    String sourcePath = _selectedPcItem!.fullPath;
    String fileName = _selectedPcItem!.name;
    String destinationFolder = _phoneCurrentPath;

    int totalBytes = _selectedPcItem!.isDirectory
        ? 0
        : File(sourcePath).lengthSync();

    await _runAdbTransferWithProgress(
      adbArgs: ['-s', serial, 'push', sourcePath, destinationFolder],
      fileName: fileName,
      totalBytes: totalBytes,
      actionVerb: 'Sending',
    );

    await _onNavigatePhone(_phoneCurrentPath);
  }

  Future<void> _onReceiveToPc() async {
    if (_selectedDevice == null ||
        _selectedPhoneItem == null ||
        _isTransferring) {
      return;
    }

    String serial = _selectedDevice!.serial;
    String sourcePhonePath = _selectedPhoneItem!.fullPath;
    String fileName = _selectedPhoneItem!.name;
    String destinationPcFolder = _pcCurrentPath;

    // Ask ADB for the exact file size in bytes on the phone before pulling
    ProcessResult sizeResult = await Process.run('adb', [
      '-s',
      serial,
      'shell',
      'stat',
      '-c',
      '%s',
      "'$sourcePhonePath'",
    ]);
    int totalBytes = int.tryParse(sizeResult.stdout.toString().trim()) ?? 0;

    await _runAdbTransferWithProgress(
      adbArgs: ['-s', serial, 'pull', sourcePhonePath, destinationPcFolder],
      fileName: fileName,
      totalBytes: totalBytes,
      actionVerb: 'Receiving',
    );

    await _onNavigatePc(_pcCurrentPath);
  }

  // ==========================================================================
  // UI BUILDERS
  // ==========================================================================

  @override
  Widget build(BuildContext context) {
    final bool isDeviceReady =
        _selectedDevice != null && _selectedDevice!.status == 'device';
    final bool canSend =
        !_isTransferring && isDeviceReady && _selectedPcItem != null;
    final bool canReceive =
        !_isTransferring && isDeviceReady && _selectedPhoneItem != null;

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.usb, size: 22),
            SizedBox(width: 10),
            Text(
              'ADB File Transfer',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
          ],
        ),
        actions: [
          _buildDeviceSelector(),
          const SizedBox(width: 8),
          IconButton(
            tooltip: 'Refresh Connected Devices',
            icon: const Icon(Icons.refresh),
            onPressed: _isTransferring ? null : _onRefreshDevices,
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: Column(
        children: [
          const Divider(height: 1),
          Expanded(
            child: Row(
              children: [
                // LEFT PANE: PC FILE BROWSER
                Expanded(
                  child: _FileBrowserPane(
                    title: 'PC Storage',
                    icon: Icons.computer,
                    currentPath: _pcCurrentPath,
                    items: _pcFiles,
                    selectedItem: _selectedPcItem,
                    accentColor: Theme.of(context).colorScheme.primary,
                    onUpPressed: () {
                      Directory parentDir = Directory(_pcCurrentPath).parent;
                      if (parentDir.path != _pcCurrentPath) {
                        _onNavigatePc(parentDir.path);
                      }
                    },
                    onRefreshPressed: () => _onNavigatePc(_pcCurrentPath),
                    onItemTap: (FileNode item) {
                      setState(() => _selectedPcItem = item);
                    },
                    onItemDoubleTap: (FileNode item) {
                      if (item.isDirectory) _onNavigatePc(item.fullPath);
                    },
                  ),
                ),

                // CENTER ACTION PANEL
                _buildCenterActionBar(canSend: canSend, canReceive: canReceive),

                // RIGHT PANE: PHONE FILE BROWSER
                Expanded(
                  child: _FileBrowserPane(
                    title: 'Android Storage',
                    icon: Icons.phone_android,
                    currentPath: _phoneCurrentPath,
                    items: isDeviceReady ? _phoneFiles : const [],
                    selectedItem: _selectedPhoneItem,
                    accentColor: Theme.of(context).colorScheme.tertiary,
                    emptyHint: isDeviceReady
                        ? 'Folder is empty'
                        : 'Connect an authorized ADB device to browse files',
                    onUpPressed: isDeviceReady
                        ? () {
                            if (_phoneCurrentPath == '/' ||
                                _phoneCurrentPath.isEmpty) {
                              return;
                            }
                            int idx = _phoneCurrentPath.lastIndexOf('/');
                            _onNavigatePhone(
                              idx <= 0
                                  ? '/'
                                  : _phoneCurrentPath.substring(0, idx),
                            );
                          }
                        : null,
                    onRefreshPressed: isDeviceReady
                        ? () => _onNavigatePhone(_phoneCurrentPath)
                        : null,
                    onItemTap: (FileNode item) {
                      setState(() => _selectedPhoneItem = item);
                    },
                    onItemDoubleTap: (FileNode item) {
                      if (item.isDirectory) _onNavigatePhone(item.fullPath);
                    },
                  ),
                ),
              ],
            ),
          ),

          // BOTTOM STATUS & PROGRESS FOOTER
          if (_isTransferring)
            LinearProgressIndicator(value: _transferProgress),
          const Divider(height: 1),
          _buildStatusBar(),
        ],
      ),
    );
  }

  Widget _buildDeviceSelector() {
    if (_devices.isEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.errorContainer,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          'No Device Connected',
          style: TextStyle(
            fontSize: 13,
            color: Theme.of(context).colorScheme.onErrorContainer,
            fontWeight: FontWeight.w500,
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<DeviceItem>(
          value: _selectedDevice,
          icon: const Icon(Icons.arrow_drop_down),
          items: _devices.map((DeviceItem device) {
            bool isAuthorized = device.status == 'device';
            return DropdownMenuItem(
              value: device,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.circle,
                    size: 10,
                    color: isAuthorized ? Colors.green : Colors.orange,
                  ),
                  const SizedBox(width: 8),
                  Text(device.toString(), style: const TextStyle(fontSize: 13)),
                ],
              ),
            );
          }).toList(),
          onChanged: _isTransferring
              ? null
              : (DeviceItem? device) {
                  setState(() => _selectedDevice = device);
                  if (device != null && device.status == 'device') {
                    _onNavigatePhone(_phoneCurrentPath);
                  }
                },
        ),
      ),
    );
  }

  Widget _buildCenterActionBar({
    required bool canSend,
    required bool canReceive,
  }) {
    return Container(
      width: 170,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        border: Border.symmetric(
          vertical: BorderSide(color: Theme.of(context).dividerColor),
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            width: double.infinity,
            height: 48,
            child: FilledButton.icon(
              onPressed: canSend ? _onSendToPhone : null,
              icon: const Icon(Icons.arrow_forward, size: 18),
              label: const Text(
                'Send to Phone',
                style: TextStyle(fontSize: 13),
              ),
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: FilledButton.tonalIcon(
              onPressed: canReceive ? _onReceiveToPc : null,
              icon: const Icon(Icons.arrow_back, size: 18),
              label: const Text(
                'Receive to PC',
                style: TextStyle(fontSize: 13),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusBar() {
    return Container(
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      color: Theme.of(context).colorScheme.surfaceContainer,
      child: Row(
        children: [
          Icon(
            _isTransferring ? Icons.sync : Icons.info_outline,
            size: 15,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _statusMessage,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// REUSABLE FILE BROWSER PANE WIDGET
// ============================================================================

class _FileBrowserPane extends StatelessWidget {
  final String title;
  final IconData icon;
  final String currentPath;
  final List<FileNode> items;
  final FileNode? selectedItem;
  final Color accentColor;
  final String emptyHint;
  final VoidCallback? onUpPressed;
  final VoidCallback? onRefreshPressed;
  final ValueChanged<FileNode> onItemTap;
  final ValueChanged<FileNode> onItemDoubleTap;

  const _FileBrowserPane({
    required this.title,
    required this.icon,
    required this.currentPath,
    required this.items,
    required this.selectedItem,
    required this.accentColor,
    this.emptyHint = 'Folder is empty',
    required this.onUpPressed,
    required this.onRefreshPressed,
    required this.onItemTap,
    required this.onItemDoubleTap,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Pane Header & Breadcrumb Path Bar
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          color: Theme.of(context).colorScheme.surfaceContainerLowest,
          child: Row(
            children: [
              Icon(icon, size: 18, color: accentColor),
              const SizedBox(width: 8),
              Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surfaceContainer,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    currentPath,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                tooltip: 'Parent Directory',
                icon: const Icon(Icons.arrow_upward, size: 18),
                visualDensity: VisualDensity.compact,
                onPressed: onUpPressed,
              ),
              IconButton(
                tooltip: 'Reload Folder',
                icon: const Icon(Icons.refresh, size: 18),
                visualDensity: VisualDensity.compact,
                onPressed: onRefreshPressed,
              ),
            ],
          ),
        ),
        const Divider(height: 1),

        // File & Folder List
        Expanded(
          child: items.isEmpty
              ? Center(
                  child: Text(
                    emptyHint,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontSize: 13,
                    ),
                  ),
                )
              : ListView.builder(
                  itemCount: items.length,
                  itemBuilder: (BuildContext context, int index) {
                    FileNode item = items[index];
                    bool isSelected = selectedItem?.fullPath == item.fullPath;

                    return InkWell(
                      onTap: () => onItemTap(item),
                      onDoubleTap: () => onItemDoubleTap(item),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        color: isSelected
                            ? accentColor.withValues(alpha: 0.14)
                            : null,
                        child: Row(
                          children: [
                            Icon(
                              item.isDirectory
                                  ? Icons.folder
                                  : Icons.insert_drive_file_outlined,
                              size: 20,
                              color: item.isDirectory
                                  ? Colors.amber.shade700
                                  : Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                item.name,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: isSelected
                                      ? FontWeight.w600
                                      : FontWeight.normal,
                                ),
                              ),
                            ),
                            if (!item.isDirectory && item.sizeLabel.isNotEmpty)
                              Text(
                                item.sizeLabel,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
