import { SEO } from "@/app/components/shared/SEO";
import {
  Header,
  LandingAvailability,
  LandingFAQ,
  LandingFeatures,
  LandingFooter,
  LandingHero,
  LandingPrivacy,
  LandingTrackers,
} from "./components";

export default function Landing() {
  return (
    <div className="min-h-screen bg-gray-50 text-gray-900 dark:bg-gray-900 dark:text-white">
      <SEO
        title="A day planner for tasks, calendar and health"
        description="Displini puts your tasks, appointments, sleep, water and medication on one timeline. Try the web planner. The iPhone app is in development."
        keywords="day planner, habit tracker, to-do list, calendar, water intake, sleep schedule, medication reminder, menstrual cycle"
        url="https://displini.com"
      />
      <Header />
      <main id="main-content">
        <LandingHero />
        <LandingFeatures />
        <LandingTrackers />
        <LandingPrivacy />
        <LandingFAQ />
        <LandingAvailability />
      </main>
      <LandingFooter />
    </div>
  );
}
