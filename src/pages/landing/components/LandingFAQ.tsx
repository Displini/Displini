import { useState } from "react";
import { Plus } from "lucide-react";
import { colors } from "@/lib/designSystem";
import styles from "../landing.module.css";
import { LandingGlassCard } from "./LandingGlassCard";

export function LandingFAQ() {
  const [openIndices, setOpenIndices] = useState<number[]>([]);

  const faqs = [
    {
      question: "What is Displini and how does it help me?",
      answer:
        "Displini is a comprehensive productivity and health tracking application that helps you build better routines, stay organized, and maintain your wellness. It combines task management, health monitoring, food tracking, fitness logging, and calendar integration in one unified platform.",
    },
    {
      question: "Can I sync Displini with my calendar?",
      answer:
        "Yes! Displini offers seamless calendar integration, allowing you to sync with popular calendar applications and keep all your scheduling in one place. You can import existing events and create new ones directly from the app.",
    },
    {
      question: "Is my health and schedule data private and editable?",
      answer:
        "Absolutely. Your privacy is our priority. All your data is encrypted and stored securely. You have full control over your information and can edit, export, or delete it at any time. We never share your personal data with third parties.",
    },
    {
      question: "How do I get support or request features?",
      answer:
        "We offer multiple ways to get support and share feedback. You can reach us through our contact form, join our Discord community, or follow us on social media. We actively listen to user feedback and regularly add new features based on community requests.",
    },
  ];

  return (
    <section
      id="faq"
      data-section="faq"
      className={`flex flex-col items-center justify-center relative bg-gray-50 dark:bg-gray-900 transition-colors duration-300 px-4 sm:px-6 py-12 pt-24 md:pt-12 ${styles.sectionViewport}`}
      style={{ zIndex: 10 }}
    >
      <div className="w-full max-w-3xl mx-auto flex flex-col items-center relative z-30">
        <h2 className="text-xl sm:text-2xl md:text-3xl font-bold text-center mb-6 sm:mb-10 md:mb-16 text-gray-900 dark:text-white px-2">
          Frequently Asked Questions
        </h2>
        <LandingGlassCard
          size="lg"
          float={false}
          className="relative z-30 w-full !p-0 sm:!p-1 md:!p-2"
        >
          <div className="divide-y divide-gray-200 dark:divide-gray-700">
            {faqs.map((faq, index) => (
              <div key={index}>
                <button
                  type="button"
                  className="w-full px-4 sm:px-5 md:px-6 py-4 sm:py-5 flex items-start gap-3 sm:gap-4 hover:bg-black/5 dark:hover:bg-white/5 transition-colors text-left"
                  onClick={() => {
                    setOpenIndices((prev) =>
                      prev.includes(index)
                        ? prev.filter((i) => i !== index)
                        : [...prev, index],
                    );
                  }}
                >
                  <span
                    className={`mt-0.5 flex h-6 w-6 shrink-0 items-center justify-center transition-transform duration-300 ${openIndices.includes(index) ? "rotate-45" : ""}`}
                    style={{ color: colors.brand.primary }}
                  >
                    <Plus className="w-5 h-5 sm:w-6 sm:h-6" />
                  </span>
                  <span className="min-w-0 flex-1 text-sm sm:text-base md:text-lg font-medium text-gray-900 dark:text-white leading-snug">
                    {faq.question}
                  </span>
                </button>
                <div
                  className={`grid transition-all duration-300 ${
                    openIndices.includes(index)
                      ? "grid-rows-[1fr] opacity-100"
                      : "grid-rows-[0fr] opacity-0"
                  }`}
                >
                  <div className="overflow-hidden">
                    <div className="px-4 sm:px-5 md:px-6 pb-4 sm:pb-5 pl-[2.75rem] sm:pl-[3.25rem] md:pl-16">
                      <p className="text-sm sm:text-base text-gray-600 dark:text-gray-300 leading-relaxed">
                        {faq.answer}
                      </p>
                    </div>
                  </div>
                </div>
              </div>
            ))}
          </div>
        </LandingGlassCard>
      </div>
    </section>
  );
}
