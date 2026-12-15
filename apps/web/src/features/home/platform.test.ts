import { afterEach, describe, expect, it, vi } from "vitest";
import type { Destination, DiscoveryHome } from "@contract";
import { historyLink, searchActions } from "./platform";

const start = "2027-02-08", end = "2027-02-12";
const flight = { origin:"YYZ", destination:"YVR", guests:"2", startDate:start, endDate:end, cabin:"Premium economy" };
afterEach(() => { vi.unstubAllEnvs(); vi.resetModules(); });

describe("platform actions use the product for the actual search", () => {
  it("keeps a return flight and a valid watch, never a watch for a malformed route or a different cabin", () => {
    expect(searchActions("flights",flight)).toEqual({
      entry:{ vertical:"flight", place:"YYZ-YVR", start, end, party:2 },
      watch:{ origin:"YYZ",destination:"YVR", guests:2, startDate:start, endDate:end, cabin:"premium_economy" },
    });
    expect(searchActions("flights",{...flight,cabin:"Any cabin"})?.watch).toBeUndefined();
    expect(searchActions("flights",{...flight,destination:"YYZ"})).toBeUndefined();
    expect(searchActions("flights",{...flight,origin:undefined})).toBeUndefined();
    expect(searchActions("flights",{...flight,cursor:"page-two"})).toBeUndefined();
    expect(historyLink({vertical:"flight",place:"YYZ",start})).toBe("/");
  });
  it("restores both car counters and local times without storing driver data", () => {
    const saved=searchActions("cars", {pickup:"YYZ",dropoff:"YUL",pickupTime:"10:30",dropoffTime:"15:30",pickupDate:start,dropoffDate:end,driverAge:"36"});
    expect(saved).toEqual({entry:{vertical:"car",place:"YYZ-YUL",start,end,startTime:"10:30",endTime:"15:30"}});
    const url=new URL(historyLink(saved!.entry),"https://example.invalid");
    expect(url.searchParams.get("dropoff")).toBe("YUL");
    expect(url.searchParams.get("pickupTime")).toBe("10:30");
    expect(url.searchParams.has("driverAge")).toBe(false);
  });
  it("retains hotel names with hyphens and does not fall through to stays for unknown data", () => {
    const entry={vertical:"hotel",place:"Aix-en-Provence",start,end,party:2};
    expect(searchActions("hotels",{destination:entry.place,startDate:start,endDate:end,guests:"2"})).toEqual({entry});
    expect(historyLink(entry)).toContain("destination=Aix-en-Provence");
    expect(historyLink({...entry,vertical:"unknown"})).toBe("/");
  });
  it("does not expose mock hotels or prepaid cars in the flights-only build", async () => {
    vi.stubEnv("NEXT_PUBLIC_DJL_DUFFEL","flights");
    const platform=await import("./platform");
    const feed={defaults:{stayStart:start,stayEnd:end,guests:2,weekends:[{start,end}]}} as DiscoveryHome;
    expect(platform.destinationLink({action:"search_hotels",name:"Paris"} as Destination,feed)).toBeNull();
    expect(platform.destinationLink({action:"search_cars",code:"YUL"} as Destination,feed)).toBeNull();
    expect(platform.historyLink({vertical:"hotel",place:"Paris",start,end})).toBe("/");
  });
});
