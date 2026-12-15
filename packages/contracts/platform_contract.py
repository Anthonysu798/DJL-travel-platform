"""Additive platform and travel discovery contract. The /v1 routes are standalone equivalents."""
def publish(schemas, model, ref, route, qp):
    s, n, b = ({"type":t} for t in ("string","integer","boolean"))
    def fields(keys): return {k:s for k in keys.split()}
    def array(name): return {"type":"array","items":ref(name)}
    def many(name): return model(dict(items=array(name)))
    schemas.update(
      GuideEntry=model(dict(**fields("id name country region airport idea plan photo thumbnail credit source license terms updated"),nights=n,moods={"type":"array","items":s},gateway=b,bundled=b)),
      GuidePage=model(dict(revision=s,total=n,items=array("GuideEntry"),nextCursor={"type":["string","null"]})),
      DiscoveryImage=model(fields("url small large alt credit")),
      Destination=model(dict(**fields("id name region country action code"),image=ref("DiscoveryImage"))),
      DestinationList=many("Destination"),
      DiscoveryRoute=model(dict(**fields("origin destination city"),image=ref("DiscoveryImage"))),
      DiscoveryDrive=model(dict(**fields("city place code"),image=ref("DiscoveryImage"))),
      DiscoveryWeekend=model(fields("start end")),
      DiscoveryPlan=model(dict(**fields("destinationId start end"),guests=n)),
      DiscoveryDefaults=model(dict(**fields("origin destination flightDate stayStart stayEnd pickup"),guests=n,weekends=array("DiscoveryWeekend"))),
      DiscoveryHome=model(dict(revision=s,destinations=array("Destination"),routes=array("DiscoveryRoute"),drives=array("DiscoveryDrive"),plans=array("DiscoveryPlan"),defaults=ref("DiscoveryDefaults"))),
      DriveList=many("DiscoveryDrive"),
      GuestSession=model(fields("token expiresAt")),
      Favorite=model(fields("domain type id")),FavoriteList=many("Favorite"),
      MergeFavorites=model(dict(consent=b)),
      TravelerPreferences=model(dict(syncHistory=b)),
      InboxItem=model(dict(**fields("id kind title detail target resourceId createdAt"),read=b),["resourceId"]),
      NotificationPage=model(dict(items=array("InboxItem"),nextCursor={"type":["string","null"]},unreadCount=n)),
      UnreadCount=model(dict(unreadCount=n)),
    )
    for name, keys, number, optional in [
        ("HistoryEntry","vertical place start end startTime endTime","party",["party","end","startTime","endTime"]),
        ("FareWatch","origin destination startDate endDate cabin","guests",["endDate"])]:
        attrs={**fields(keys), number:n}
        schemas[name+"Request"]=model(attrs,optional)
        schemas[name]=model(dict(id=s,**attrs),optional)
        schemas[name+"List"]=many(name)
    route("GET","/discovery/guide","travelGuide","GuidePage",params=[qp("cursor"),qp("limit",n),qp("q"),qp("region"),qp("mood"),qp("locale")],secure=False)
    for path,name,out in [
      ("discovery/home","discoveryHome","DiscoveryHome"),("discovery/collections/{id}","discoveryCollection","DestinationList"),
      ("discovery/weekend-drives","weekendDrives","DriveList"),("discovery/flight-deals","flightDeals","OfferPage"),
      ("destinations","destinations","DestinationList"),("destinations/popular","popularDestinations","DestinationList"),
      ("destinations/{id}","destination","Destination")]:
        route("GET","/"+path,name,out,params=[qp("locale")],secure=False)
    route("POST","/guest-sessions","guestSession","GuestSession","Empty",secure=False)
    for verb,path,name,out,body in [
      ("GET","favorites","favorites","FavoriteList",None),
      ("PUT","favorites/{domain}/{type}/{id}","saveFavorite","FavoriteList","Empty"),
      ("DELETE","favorites/{domain}/{type}/{id}","deleteFavorite","FavoriteList",None),
      ("POST","favorites/merge","mergeFavorites","FavoriteList","MergeFavorites"),
      ("GET","preferences","preferences","TravelerPreferences",None),
      ("PUT","preferences","updatePreferences","TravelerPreferences","TravelerPreferences"),
      ("GET","search-history","searchHistory","HistoryEntryList",None),
      ("POST","search-history","saveSearch","HistoryEntryList","HistoryEntryRequest"),
      ("DELETE","search-history/{id}","deleteSearch","HistoryEntryList",None),
      ("DELETE","search-history","clearSearches","HistoryEntryList",None),
      ("GET","notifications","notifications","NotificationPage",None),
      ("GET","notifications/unread-count","unreadCount","UnreadCount",None),
      ("PUT","notifications/{id}/read","readNotification","UnreadCount","Empty"),
      ("POST","notifications/read-all","readAllNotifications","UnreadCount","Empty"),
      ("DELETE","notifications/{id}","dismissNotification","UnreadCount",None),
      ("GET","fare-watches","fareWatches","FareWatchList",None),
      ("POST","fare-watches","watchFare","FareWatchList","FareWatchRequest"),
      ("DELETE","fare-watches/{id}","unwatchFare","FareWatchList",None)]:
        args=[qp("cursor"),qp("limit",n)] if path=="notifications" else []
        if "{domain}" in path:
            args.extend({"in":"path","name":key,"required":True,"schema":s} for key in ("domain","type"))
        op=route(verb,"/"+path,name,out,body,params=args)
        if path=="favorites/merge":
            op["security"]=[{"session":[],"guest":[]}]
        elif path.startswith(("favorites","notifications")):
            op["security"]=[{"session":[]},{"guest":[]}]
