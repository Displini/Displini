import { SOCIAL_LINKS } from "../constants";

const LINK_STYLE =
  "inline-flex min-h-11 items-center text-gray-300 underline-offset-4 hover:text-white hover:underline active:text-gray-300 focus-visible:outline focus-visible:outline-2 focus-visible:outline-white md:min-h-8";

const LINK_GROUPS = [
  {
    title: "Displini",
    links: [
      { label: "Pricing", href: "/pricing" },
      { label: "Roadmap", href: "/roadmap" },
      { label: "About", href: "/about" },
    ],
  },
  {
    title: "Support",
    links: [
      { label: "Contact", href: "/contact" },
      { label: "Feature requests", href: "/feature-requests" },
      { label: "Collaborations", href: "/collaboration" },
    ],
  },
  {
    title: "Legal",
    links: [
      { label: "Privacy policy", href: "/privacy" },
      { label: "Terms of service", href: "/terms" },
    ],
  },
  { title: "Follow", links: SOCIAL_LINKS },
];

/** Site footer, shared by every public page. */
export function LandingFooter() {
  return (
    <footer className="bg-gray-950 text-white">
      <div className="mx-auto max-w-6xl px-6 py-12 md:py-16">
        <div className="grid gap-12 lg:grid-cols-12">
          <a
            href="/"
            aria-label="Displini home"
            className="self-start justify-self-start focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-4 focus-visible:outline-white lg:col-span-4"
          >
            <img src="/logos/Displini_Logo_text_white.svg" alt="" width="200" height="48" className="h-12 w-auto" loading="lazy" />
          </a>
          <div className="grid grid-cols-2 gap-8 md:grid-cols-4 lg:col-span-8">
            {LINK_GROUPS.map((group) => (
              <div key={group.title}>
                <h2 className="mb-2 font-semibold">{group.title}</h2>
                <ul>
                  {group.links.map((link) => (
                    <li key={link.href}>
                      <a
                        href={link.href}
                        className={LINK_STYLE}
                        {...(link.href.startsWith("https") && { target: "_blank", rel: "noopener noreferrer" })}
                      >
                        {link.label}
                      </a>
                    </li>
                  ))}
                </ul>
              </div>
            ))}
          </div>
        </div>
        <p className="mt-12 border-t border-gray-700 pt-6 text-sm text-gray-300">
          © {new Date().getFullYear()} Displini. All rights reserved.
        </p>
      </div>
    </footer>
  );
}
