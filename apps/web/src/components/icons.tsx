// One icon family for the traveler site: Hugeicons, free Stroke Rounded (@hugeicons/core-free-icons),
// exposed under stable local names so call sites never import the icon set directly.
// HugeiconsIcon has no hooks, so these render in server and client components alike.
import type { ComponentProps } from "react";
import { HugeiconsIcon } from "@hugeicons/react";
import * as H from "@hugeicons/core-free-icons";

type IconData = ComponentProps<typeof HugeiconsIcon>["icon"];
// `weight` keeps the earlier call sites working: light and bold change the stroke, fill fills the glyph.
export type IconProps = Omit<ComponentProps<typeof HugeiconsIcon>, "icon" | "ref"> & { weight?: "light" | "regular" | "bold" | "fill" };

const strokes = { light: 1.25, regular: undefined, bold: 2.2, fill: undefined } as const;

function wrap(icon: IconData) {
  function Icon({ weight = "regular", strokeWidth, className, ...props }: IconProps) {
    return <HugeiconsIcon icon={icon} strokeWidth={strokeWidth ?? strokes[weight]}
      className={[weight === "fill" ? "icon-fill" : "", className].filter(Boolean).join(" ") || undefined} {...props} />;
  }
  return Icon;
}

export const AirVent = wrap(H.AirVentIcon);
export const AlertCircle = wrap(H.AlertCircleIcon);
export const Armchair = wrap(H.Sofa01Icon);
export const ArrowLeft = wrap(H.ArrowLeft02Icon);
export const ArrowRight = wrap(H.ArrowRight02Icon);
export const ArrowUpRight = wrap(H.ArrowUpRight01Icon);
export const BadgeCheck = wrap(H.CheckmarkBadge01Icon);
export const Ban = wrap(H.UnavailableIcon);
export const BedDouble = wrap(H.BedDoubleIcon);
export const Building2 = wrap(H.Building03Icon);
export const CalendarCheck = wrap(H.CalendarCheckIn01Icon);
export const CalendarClock = wrap(H.Calendar04Icon);
export const CalendarDays = wrap(H.Calendar03Icon);
export const CalendarX = wrap(H.CalendarRemove01Icon);
export const Check = wrap(H.Tick02Icon);
export const CheckIcon = wrap(H.Tick02Icon);
export const ChevronDown = wrap(H.ArrowDown01Icon);
export const ChevronDownIcon = wrap(H.ArrowDown01Icon);
export const ChevronLeft = wrap(H.ArrowLeft01Icon);
export const ChevronRight = wrap(H.ArrowRight01Icon);
export const ChevronLeftIcon = wrap(H.ArrowLeft01Icon);
export const ChevronRightIcon = wrap(H.ArrowRight01Icon);
export const CircleHelp = wrap(H.HelpCircleIcon);
export const Clock = wrap(H.Clock01Icon);
export const Copy = wrap(H.Copy01Icon);
export const CreditCard = wrap(H.CreditCardIcon);
export const Eye = wrap(H.ViewIcon);
export const EyeOff = wrap(H.ViewOffSlashIcon);
export const FileText = wrap(H.File01Icon);
export const LayoutDashboard = wrap(H.DashboardSquare01Icon);
export const LifeBuoy = wrap(H.LifebuoyIcon);
export const ListChecks = wrap(H.CheckListIcon);
export const Lock = wrap(H.SquareLock01Icon);
export const LogIn = wrap(H.Login01Icon);
export const LogOut = wrap(H.Logout01Icon);
export const Luggage = wrap(H.Luggage01Icon);
export const MapPin = wrap(H.Location01Icon);
export const Minus = wrap(H.MinusSignIcon);
export const Plane = wrap(H.Airplane01Icon);
export const PlaneLanding = wrap(H.AirplaneLanding01Icon);
export const PlaneTakeoff = wrap(H.AirplaneTakeOff01Icon);
export const Plus = wrap(H.PlusSignIcon);
export const ReceiptText = wrap(H.Invoice01Icon);
export const RefreshCw = wrap(H.RefreshIcon);
export const Search = wrap(H.Search01Icon);
export const ShieldAlert = wrap(H.SecurityWarningIcon);
export const ShieldCheck = wrap(H.SecurityCheckIcon);
export const SlidersHorizontal = wrap(H.FilterHorizontalIcon);
export const UserRound = wrap(H.UserIcon);
export const UserRoundCog = wrap(H.UserSettings01Icon);
export const UserRoundPlus = wrap(H.UserAdd01Icon);
export const Users = wrap(H.UserGroupIcon);
export const Waves = wrap(H.SwimmingIcon);
export const Wifi = wrap(H.Wifi01Icon);
export const WifiOff = wrap(H.WifiOff01Icon);
export const XCircle = wrap(H.CancelCircleIcon);
export const MoreHorizontalIcon = wrap(H.MoreHorizontalIcon);
export const Island = wrap(H.Beach02Icon);
export const Lighthouse = wrap(H.LighthouseIcon);
export const Mountains = wrap(H.MountainIcon);
export const Snowflake = wrap(H.SnowflakeIcon);
export const Sailboat = wrap(H.SailboatIcon);
export const CastleTurret = wrap(H.Castle01Icon);
export const TreeEvergreen = wrap(H.Tree01Icon);
export const Globe = wrap(H.Globe02Icon);
export const Handshake = wrap(H.Agreement01Icon);
export const DeviceMobile = wrap(H.SmartPhone01Icon);
export const Headset = wrap(H.HeadsetIcon);
export const Star = wrap(H.StarIcon);
export const Briefcase = wrap(H.Briefcase01Icon);
export const Compass = wrap(H.Compass01Icon);
export const Edit = wrap(H.Edit02Icon);
export const Discover = wrap(H.DiscoverCircleIcon);
export const ArrowsLeftRight = wrap(H.ArrowDataTransferHorizontalIcon);
export const Tag = wrap(H.Tag01Icon);
export const Leaf = wrap(H.Leaf01Icon);
export const CityBuildings = wrap(H.City01Icon);
export const Anchor = wrap(H.AnchorIcon);
export const Coins = wrap(H.Coins01Icon);
// Car rentals (registered in lib/products.ts, hidden until the car kind ships).
export const Car = wrap(H.Car01Icon);
export const CarTransmission = wrap(H.CarTransmissionIcon);
export const Steering = wrap(H.SteeringIcon);
export const Ticket = wrap(H.Ticket01Icon);
export const Scale = wrap(H.JusticeScale01Icon);
export const CarSide = wrap(H.Car03Icon);
export const CabinSeat = wrap(H.AirplaneSeatIcon);
export const Seat = wrap(H.SeatSelectorIcon);
export const Door = wrap(H.Door01Icon);
export const Fuel = wrap(H.FuelStationIcon);
export const Speedometer = wrap(H.DashboardSpeed01Icon);
export const Key = wrap(H.Key01Icon);
export const IdCard = wrap(H.LicenseIcon);
export const Road = wrap(H.Road01Icon);
export const Shuttle = wrap(H.Bus01Icon);
export const Airport = wrap(H.AirportIcon);
export const DepositHold = wrap(H.MoneySecurityIcon);
export const Route = wrap(H.Route01Icon);
export const Info = wrap(H.InformationCircleIcon);
export const Hourglass = wrap(H.HourglassIcon);
// Account dashboard and support desk.
export const PlaneDeparture = wrap(H.AirplaneTakeOff01Icon);
export const TicketStub = wrap(H.Ticket02Icon);
export const MoneyBack = wrap(H.MoneyReceiveSquareIcon);
export const SupportAgent = wrap(H.CustomerSupportIcon);
export const SidebarToggle = wrap(H.SidebarLeft01Icon);
export const Close = wrap(H.Cancel01Icon);
export const Send = wrap(H.SentIcon);
export const AssistantSpark = wrap(H.AiChat02Icon);
export const Sparkles = wrap(H.SparklesIcon);
export const CaseFolder = wrap(H.FolderAddIcon);
export const CaseOpen = wrap(H.Folder01Icon);
export const MessageChat = wrap(H.Message01Icon);
export const CheckCircle = wrap(H.CheckmarkCircle02Icon);
export const AlertTriangle = wrap(H.Alert02Icon);
export const CommandKey = wrap(H.CommandIcon);
export const ReturnKey = wrap(H.ArrowTurnBackwardIcon);
export const History = wrap(H.Clock04Icon);
export const Archive = wrap(H.Archive02Icon);
