"""Traveler support desk (v1.4.0): cases on the traveler's own bookings and the help assistant. Additive."""
def publish(schemas, model, ref, route, enum):
    s, n, b = ({"type":t} for t in ("string","integer","boolean"))
    nullable = {"type":["string","null"]}
    topic = enum("receipt","cancellation","pending","refund","checkIn","carReturn","other")
    schemas.update(
      SupportTopic=topic,
      SupportMessage=model(dict(id=s,author=enum("traveler","agent","system"),body=s,createdAt=s)),
      SupportPreview=model(dict(author=s,body=s)),
      SupportCase=model(dict(id=s,reference=s,topic=ref("SupportTopic"),subject=s,priority=enum("normal","urgent"),
        status=enum("open","awaiting_traveler","resolved","closed"),version=n,bookingId=nullable,bookingTitle=nullable,
        createdAt=s,updatedAt=s,messageCount=n,lastMessage=ref("SupportPreview"),
        messages={"type":"array","items":ref("SupportMessage")}),["lastMessage","messages"]),
      SupportCaseList=model(dict(items={"type":"array","items":ref("SupportCase")})),
      OpenSupportCase=model(dict(topic=ref("SupportTopic"),subject={**s,"minLength":3,"maxLength":120},
        message={**s,"minLength":1,"maxLength":2000},bookingId=nullable,priority=enum("normal","urgent")),["topic","bookingId","priority"]),
      SupportReply=model(dict(message={**s,"minLength":1,"maxLength":2000})),
      AssistantTurn=model(dict(role=enum("user","assistant"),text={**s,"minLength":1,"maxLength":2000})),
      AssistantRequest=model(dict(messages={"type":"array","items":ref("AssistantTurn"),"description":"1 to 20 turns, starting and ending with the traveler."})),
      AssistantReply=model(dict(text=s,topic=ref("SupportTopic"),suggestCase=b,provider=s)),
    )
    owner = "Owner-scoped. Another traveler's case or booking is unavailable."
    route("GET","/support/cases","supportCases","SupportCaseList",desc=owner+" Most recently updated first, without messages.")
    route("POST","/support/cases","openSupportCase","SupportCase","OpenSupportCase",desc=owner+" bookingId must be one of the traveler's bookings.")
    route("GET","/support/cases/{id}","supportCase","SupportCase",desc=owner+" Includes the full message thread.")
    route("POST","/support/cases/{id}/messages","replySupportCase","SupportCase","SupportReply",desc=owner+" A closed case refuses replies with CASE_CLOSED.")
    route("POST","/support/cases/{id}/close","closeSupportCase","SupportCase","Empty",desc=owner+" Idempotent.")
    route("POST","/support/assistant","supportAssistant","AssistantReply","AssistantRequest",
      desc="Answers from the published help topics and a summary of the traveler's own bookings. It never changes a booking. "
           "provider names the adapter that answered (mock when no live provider is configured or it failed). RATE_LIMITED after 30 questions in 10 minutes.")
