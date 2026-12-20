package com.mediadl.app

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject

/** Persists finished downloads natively so history survives even when the UI is closed. */
object HistoryStore {
    private const val PREF = "history"
    private const val KEY = "items"
    private const val MAX = 500

    private fun read(ctx: Context): MutableList<JSONObject> {
        val raw = ctx.getSharedPreferences(PREF, Context.MODE_PRIVATE).getString(KEY, "[]") ?: "[]"
        val arr = try { JSONArray(raw) } catch (e: Exception) { JSONArray() }
        val list = ArrayList<JSONObject>()
        for (i in 0 until arr.length()) {
            val o = arr.optJSONObject(i)
            if (o != null) list.add(o)
        }
        return list
    }

    private fun write(ctx: Context, list: List<JSONObject>) {
        val arr = JSONArray()
        for (o in list.take(MAX)) arr.put(o)
        ctx.getSharedPreferences(PREF, Context.MODE_PRIVATE).edit().putString(KEY, arr.toString()).apply()
    }

    @Synchronized
    fun all(ctx: Context): List<JSONObject> = read(ctx)

    @Synchronized
    fun add(ctx: Context, item: JSONObject) {
        val list = read(ctx)
        list.add(0, item)
        write(ctx, list)
    }

    @Synchronized
    fun remove(ctx: Context, id: String): JSONObject? {
        val list = read(ctx)
        val found = list.firstOrNull { it.optString("id") == id } ?: return null
        list.remove(found)
        write(ctx, list)
        return found
    }

    @Synchronized
    fun clear(ctx: Context) {
        ctx.getSharedPreferences(PREF, Context.MODE_PRIVATE).edit().remove(KEY).apply()
    }

    fun toMap(o: JSONObject): Map<String, Any?> {
        val m = HashMap<String, Any?>()
        val keys = o.keys()
        while (keys.hasNext()) {
            val k = keys.next()
            m[k] = o.opt(k)
        }
        return m
    }
}
