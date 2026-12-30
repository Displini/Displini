import {
  BookOpen,
  Briefcase,
  Droplet,
  Dumbbell,
  GraduationCap,
  Heart,
  Moon,
  Pill,
  Utensils,
  type LucideIcon,
} from "lucide-react";

export const PLANNER_PARTS = [
  {
    title: "Reminders",
    description: "For anything you want to remember that has no time yet. Give it a time when you know it.",
  },
  {
    title: "To Do",
    description: "Your day from waking up to going to bed. Free time shows up between tasks, so you can see what still fits.",
  },
  {
    title: "Calendar",
    description: "The whole month, with appointments and tasks together.",
  },
  {
    title: "AI",
    description: "In the iPhone app, it finds free time in your day for the reminders you saved.",
  },
] as const;

export const TRACKERS: { title: string; description: string; icon: LucideIcon }[] = [
  { title: "Sleep", description: "Bedtime, wake-up time and time to wind down", icon: Moon },
  { title: "Water", description: "A daily goal and what you drank so far", icon: Droplet },
  { title: "Food", description: "What you ate and when", icon: Utensils },
  { title: "Medication", description: "What to take and at what time", icon: Pill },
  { title: "Cycle", description: "Your period and when to expect the next one", icon: Heart },
  { title: "Sport", description: "Your workouts, in the iPhone app", icon: Dumbbell },
  { title: "Work", description: "Working hours and breaks", icon: Briefcase },
  { title: "School", description: "Classes, assignments and exams", icon: GraduationCap },
  { title: "Journal", description: "A few lines about your day", icon: BookOpen },
];

export const AVAILABILITY = [
  { device: "Web", status: "Try it now", detail: "Open it in your browser. You don't need an account." },
  { device: "iPhone and iPad", status: "In development", detail: "We're building and testing the app. It isn't in the App Store yet." },
  { device: "Mac and Apple Watch", status: "After iPhone", detail: "These follow once the iPhone app is finished." },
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
