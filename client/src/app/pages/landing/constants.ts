import { colors } from "@/lib/designSystem";
import {
  Bell,
  BookOpen,
  Briefcase,
  Calendar,
  CheckSquare,
  Droplet,
  Dumbbell,
  Footprints,
  GraduationCap,
  Heart,
  Moon,
  Pill,
  Sparkles,
  Utensils,
  type LucideIcon,
} from "lucide-react";

export const PLANNER_PARTS = [
  {
    id: "reminders",
    icon: Bell,
    title: "Reminders",
    description: "For anything you want to remember that has no time yet. Give it a time when you know it.",
  },
  {
    id: "todo",
    icon: CheckSquare,
    title: "To Do",
    description: "Your day from waking up to going to bed. Free time shows up between tasks, so you can see what still fits.",
  },
  {
    id: "calendar",
    icon: Calendar,
    title: "Calendar",
    description: "The whole month, with appointments and tasks together.",
  },
  {
    id: "ai",
    icon: Sparkles,
    title: "AI",
    description: "In the iPhone app, it finds free time in your day for the reminders you saved.",
  },
] as const;

export type PlannerPart = (typeof PLANNER_PARTS)[number]["id"];

export const TRACKERS: { title: string; description: string; icon: LucideIcon; color: string }[] = [
  { title: "Sleep", description: "Bedtime, wake-up time and time to wind down", icon: Moon, color: colors.features.sleep },
  { title: "Water", description: "A daily goal and what you drank so far", icon: Droplet, color: colors.features.water },
  { title: "Food", description: "What you ate and when", icon: Utensils, color: colors.features.food },
  { title: "Medication", description: "What to take and at what time", icon: Pill, color: colors.features.medication },
  { title: "Cycle", description: "Your period and when to expect the next one", icon: Heart, color: colors.features.menstrual },
  { title: "Sport", description: "Your workouts, in the iPhone app", icon: Dumbbell, color: colors.features.sport },
  { title: "Steps", description: "Your steps for the day, in the iPhone app", icon: Footprints, color: colors.features.steps },
  { title: "Work", description: "Working hours and breaks", icon: Briefcase, color: colors.features.office },
  { title: "School", description: "Classes, assignments and exams", icon: GraduationCap, color: colors.features.school },
  { title: "Journal", description: "A few lines about your day", icon: BookOpen, color: colors.features.journal },
];

export const AVAILABILITY = [
  { device: "Web", status: "Try it now", detail: "Open it in your browser. You don't need an account." },
  { device: "iPhone and iPad", status: "In development", detail: "We're building and testing the app. It isn't in the App Store yet." },
  { device: "Mac and Apple Watch", status: "After iPhone", detail: "These follow once the iPhone app is finished." },
] as const;

/** Only what is true today. Change it together with PrivacyView in the Apple app. */
export const PRIVACY_FACTS = [
  {
    title: "Where it is stored",
    text: "In the iPhone app, what you enter stays on your phone. There is no account and we can't see it. The web planner keeps what you type in your browser, so anyone who uses that browser can read it.",
  },
  {
    title: "Your health",
    text: "Your cycle, medication and other health details get extra protection under the GDPR, the privacy law of the European Union. We don't receive them, and nobody uses them for ads. The AI in the app never uses your medication or cycle.",
  },
  {
    title: "Your rights",
    text: "Under the GDPR you can see, correct, copy and delete your data. In the iPhone app you do that yourself, with Export My Data and Delete All Data. In the web planner, clearing your browser data deletes everything.",
  },
  {
    title: "What leaves your phone",
    text: "Only what a feature needs, and only when you use it. A barcode you scan goes to Open Food Facts and a place you search for goes to Apple Maps. If you connect your email, the app reads it straight from your own provider.",
  },
  {
    title: "How it is protected",
    text: "Your iPhone encrypts what the app stores when you use a passcode. In the app switcher, Displini hides what is on your screen. This website uses an encrypted connection.",
  },
  {
    title: "This website",
    text: "Google Analytics only loads if you accept it. You can change your mind on the privacy page.",
  },
] as const;

export const SOCIAL_LINKS = [
  { label: "Instagram", href: "https://www.instagram.com/displini/" },
  { label: "TikTok", href: "https://www.tiktok.com/@displini?lang=en" },
  { label: "X", href: "https://x.com/displini_" },
  { label: "YouTube", href: "https://www.youtube.com/@Displini" },
] as const;

export const BREAKPOINTS = {
  MOBILE: 768,
  TABLET: 1024,
} as const;
