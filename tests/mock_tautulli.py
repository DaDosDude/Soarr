# Tautulli for the tests under /tt/api/v2?apikey=k1&cmd=… (shapes after Tautulli's API docs; get_activity,
# get_history, get_home_stats, get_tautulli_info, terminate_session). {response: {result, message, data}}.
def reset():
    global SESSIONS, LOG
    LOG = []
    SESSIONS = [
        {"session_key": "11", "session_id": "abc", "media_type": "episode", "grandparent_title": "The Expanse",
         "parent_media_index": "1", "media_index": "3", "title": "Remember the Cant", "friendly_name": "dos",
         "player": "Plex for Android", "state": "playing", "progress_percent": "40", "transcode_decision": "direct play",
         "stream_video_full_resolution": "1080p", "bandwidth": "8200", "location": "lan", "grandparent_thumb": "/library/metadata/1/thumb/1"},
        {"session_key": "12", "session_id": "def", "media_type": "movie", "title": "Dune", "year": "2021", "friendly_name": "family",
         "player": "Chrome", "state": "paused", "progress_percent": "75", "transcode_decision": "transcode",
         "stream_video_full_resolution": "720p", "bandwidth": "4000", "location": "wan", "thumb": "/library/metadata/2/thumb/1"}]
reset()

def handle(h, u, q):
    one = lambda k, d=None: (q.get(k) or [d])[0]
    h.server.log.append({"method": "GET", "path": u.path, "query": u.query, "body": ""})
    ok = lambda data: h.send(200, {"response": {"result": "success", "message": None, "data": data}})
    if one("apikey") != "k1": return h.send(200, {"response": {"result": "error", "message": "Invalid apikey", "data": {}}})
    c = one("cmd")
    if c == "get_tautulli_info": return ok({"tautulli_version": "v2.15.2"})
    if c == "get_activity":
        return ok({"stream_count": str(len(SESSIONS)), "stream_count_transcode": 1, "total_bandwidth": 12200,
                   "lan_bandwidth": 8200, "wan_bandwidth": 4000, "sessions": SESSIONS})
    if c == "get_history":
        rows = [{"date": 1797400000, "friendly_name": "dos", "full_title": "Andor - Kassa", "media_type": "episode",
                 "grandparent_title": "Andor", "parent_media_index": 1, "media_index": 1, "title": "Kassa",
                 "player": "Plex Web", "percent_complete": 100}]
        return ok({"recordsFiltered": 1, "recordsTotal": 1, "data": rows})
    if c == "get_home_stats":
        return ok([{"stat_id": "top_movies", "stat_title": "Most Watched Movies", "rows": [{"title": "Dune", "total_plays": 3}]},
                   {"stat_id": "top_users", "stat_title": "Most Active Users", "rows": [{"friendly_name": "dos", "total_plays": 12}]},
                   {"stat_id": "top_music", "stat_title": "Most Played Artists", "rows": []}])
    if c == "terminate_session":
        before = len(SESSIONS)
        SESSIONS[:] = [s for s in SESSIONS if s["session_id"] != one("session_id")]
        if len(SESSIONS) == before: return h.send(200, {"response": {"result": "error", "message": "No session found", "data": {}}})
        return ok({})
    return h.send(200, {"response": {"result": "error", "message": "Unknown command", "data": {}}})
