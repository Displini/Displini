import { Plus } from "lucide-react";

const FAQS = [
  {
    question: "What is Displini?",
    answer:
      "A day planner. It shows your tasks and appointments on a timeline, together with things like sleep, water and medication if you want to track them.",
  },
  {
    question: "Can I connect my own calendar?",
    answer:
      "Not in the web planner. The iPhone app can show the calendars that are already on your phone.",
  },
  {
    question: "Where is my data stored?",
    answer:
      "The web planner keeps your tasks in your own browser. They don't move to your other devices, and clearing your browser data deletes them. We only use Google Analytics on this site if you accept it.",
  },
  {
    question: "How do I ask a question or suggest something?",
    answer: "Send us a message on Instagram, TikTok or X. You'll find the links on this site.",
  },
];

/** Questions that open with the browser's own disclosure element. */
export function LandingFAQ() {
  return (
    <section
      id="faq"
      data-section="faq"
      className="border-t border-gray-200 text-gray-900 dark:border-gray-700 dark:text-white"
    >
      <div className="mx-auto grid max-w-6xl gap-8 px-6 py-16 md:py-24 lg:grid-cols-12 lg:gap-16">
        <h2 className="text-3xl font-medium leading-tight tracking-tight md:text-4xl lg:col-span-4">Questions</h2>
        <div className="border-b border-gray-200 dark:border-gray-700 lg:col-span-8">
          {FAQS.map((faq) => (
            <details key={faq.question} className="group border-t border-gray-200 dark:border-gray-700">
              <summary className="flex min-h-14 cursor-pointer list-none items-center justify-between gap-4 py-4 font-semibold focus-visible:outline focus-visible:outline-2 focus-visible:outline-gray-900 dark:focus-visible:outline-white [&::-webkit-details-marker]:hidden">
                {faq.question}
                <Plus
                  aria-hidden="true"
                  className="h-5 w-5 shrink-0 transition-transform group-open:rotate-45 motion-reduce:transition-none"
                />
              </summary>
              <p className="max-w-prose pb-5 leading-relaxed text-gray-600 dark:text-gray-300">{faq.answer}</p>
            </details>
          ))}
        </div>
      </div>
    </section>
  );
}
