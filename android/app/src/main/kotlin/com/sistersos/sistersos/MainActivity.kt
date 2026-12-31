package com.sistersos.sistersos

import android.provider.ContactsContract
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val contactsChannel = "sistersos/contacts"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, contactsChannel)
            .setMethodCallHandler { call, result ->
                if (call.method == "getContacts") {
                    try {
                        result.success(readContacts())
                    } catch (error: SecurityException) {
                        result.error("permission_denied", "Allow contacts access to find family and friends.", null)
                    } catch (error: Exception) {
                        result.error("contacts_failed", error.message ?: "Could not read contacts.", null)
                    }
                } else {
                    result.notImplemented()
                }
            }
    }

    /** Returns every phone contact as {name, phone}. Permission is requested from Dart first. */
    private fun readContacts(): List<Map<String, String>> {
        val out = ArrayList<Map<String, String>>()
        val projection = arrayOf(
            ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME,
            ContactsContract.CommonDataKinds.Phone.NUMBER
        )
        val cursor = contentResolver.query(
            ContactsContract.CommonDataKinds.Phone.CONTENT_URI,
            projection,
            null,
            null,
            ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME + " ASC"
        ) ?: return out
        cursor.use { c ->
            val nameIndex = c.getColumnIndex(ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME)
            val numberIndex = c.getColumnIndex(ContactsContract.CommonDataKinds.Phone.NUMBER)
            while (c.moveToNext() && out.size < 5000) {
                val name = if (nameIndex >= 0) c.getString(nameIndex) ?: "" else ""
                val number = if (numberIndex >= 0) c.getString(numberIndex) ?: "" else ""
                if (number.isNotBlank()) {
                    out.add(mapOf("name" to name, "phone" to number))
                }
            }
        }
        return out
    }
}
