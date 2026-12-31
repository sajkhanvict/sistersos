package com.sistersos.sistersos

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.ContactsContract
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val contactsChannel = "sistersos/contacts"
    private val locationChannel = "sistersos/location"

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
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, locationChannel)
            .setMethodCallHandler { call, result ->
                if (call.method == "getLocation") {
                    requestCurrentLocation(result)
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

    /**
     * Asks Android for one location fix. Uses the newest GPS or network fix, waits up to
     * a few seconds for a fresh accurate fix, then falls back to the last known position.
     * Dart gets either {lat, lng, accuracy} or an error code.
     */
    private fun requestCurrentLocation(result: MethodChannel.Result) {
        val fine = checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED
        val coarse = checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED
        if (!fine && !coarse) {
            result.error("permission_denied", "Allow location access so your Circle can see where you are.", null)
            return
        }
        val manager = getSystemService(Context.LOCATION_SERVICE) as? LocationManager
        if (manager == null) {
            result.error("location_unavailable", "Location is not available on this phone.", null)
            return
        }
        val providers = ArrayList<String>()
        try {
            if (manager.isProviderEnabled(LocationManager.GPS_PROVIDER)) providers.add(LocationManager.GPS_PROVIDER)
            if (manager.isProviderEnabled(LocationManager.NETWORK_PROVIDER)) providers.add(LocationManager.NETWORK_PROVIDER)
        } catch (_: Exception) {
            // Fall through to the provider check below.
        }
        if (providers.isEmpty()) {
            result.error("location_unavailable", "Turn on phone location (GPS) and try again.", null)
            return
        }

        var bestLast: Location? = null
        for (provider in providers + LocationManager.PASSIVE_PROVIDER) {
            try {
                val candidate = manager.getLastKnownLocation(provider) ?: continue
                val previous = bestLast
                if (previous == null || isBetterLocation(candidate, previous)) bestLast = candidate
            } catch (_: SecurityException) {
                result.error("permission_denied", "Allow location access so your Circle can see where you are.", null)
                return
            } catch (_: Exception) {
                // Ignore providers that are not ready.
            }
        }

        var finished = false
        val handler = Handler(Looper.getMainLooper())
        lateinit var listener: LocationListener
        lateinit var timeout: Runnable

        fun finish(location: Location?) {
            if (finished) return
            finished = true
            handler.removeCallbacks(timeout)
            try {
                manager.removeUpdates(listener)
            } catch (_: Exception) {
                // Updates were never registered.
            }
            val chosen = location ?: bestLast
            if (chosen == null) {
                result.error("location_unavailable", "Could not get a location fix. Turn on GPS and try again.", null)
            } else {
                result.success(
                    mapOf(
                        "lat" to chosen.latitude,
                        "lng" to chosen.longitude,
                        "accuracy" to chosen.accuracy.toDouble()
                    )
                )
            }
        }

        listener = object : LocationListener {
            override fun onLocationChanged(location: Location) {
                if (finished) return
                val previous = bestLast
                if (previous == null || isBetterLocation(location, previous)) bestLast = location
                if (location.accuracy <= 75f) finish(location)
            }

            override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) {}

            override fun onProviderEnabled(provider: String) {}

            override fun onProviderDisabled(provider: String) {}
        }
        timeout = Runnable { finish(null) }

        try {
            for (provider in providers) {
                manager.requestLocationUpdates(provider, 0L, 0f, listener, Looper.getMainLooper())
            }
            handler.postDelayed(timeout, 6000L)
        } catch (_: SecurityException) {
            finished = true
            result.error("permission_denied", "Allow location access so your Circle can see where you are.", null)
        } catch (_: Exception) {
            finished = true
            result.error("location_unavailable", "Could not start location updates.", null)
        }
    }

    private fun isBetterLocation(candidate: Location, current: Location): Boolean {
        val timeDeltaNanos = candidate.elapsedRealtimeNanos - current.elapsedRealtimeNanos
        val twoMinutes = 2L * 60L * 1000000000L
        if (timeDeltaNanos > twoMinutes) return true
        if (timeDeltaNanos < -twoMinutes) return false
        val accuracyDelta = (candidate.accuracy - current.accuracy).toLong()
        if (accuracyDelta < 0) return true
        if (accuracyDelta > 20) return false
        return timeDeltaNanos > 0
    }
}
