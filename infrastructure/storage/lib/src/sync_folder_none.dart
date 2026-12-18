import 'dart:io';

/// Where there is no way to sync a folder (no dart:ffi, as on the web):
/// false, and the caller goes on, as on Windows.
bool syncFolder(Directory folder) => false;
