import { useState } from "react";
import { Button } from "@/components/ui/button";
import {
  X,
  Moon,
  Heart,
  Pill,
  Droplets,
  Briefcase,
  GraduationCap,
  BookOpen,
  Dumbbell,
  BarChart3,
  Settings,
  Sun,
  ChevronDown,
  ChevronRight,
  Laptop,
  HeartPulse,
  Utensils,
} from "lucide-react";
import { colors } from "@/lib/designSystem";

interface FeaturesSidebarProps {
  isOpen: boolean;
  onClose: () => void;
  isClosing?: boolean;
  onStatsClick?: () => void;
  onSettingsClick?: () => void;
  onFeatureClick?: (feature: string) => void;
}

type FeatureItem = {
  id: string;
  name: string;
  icon: React.ComponentType<{ className?: string; style?: React.CSSProperties }>;
  color: string;
};

const categories = [
  {
    id: "productivity",
    name: "Productivity",
    icon: Laptop,
    color: colors.features.office,
    features: [
      { id: "work", name: "Office", icon: Briefcase, color: colors.features.office },
      { id: "school", name: "School", icon: GraduationCap, color: colors.features.school },
    ] as FeatureItem[],
  },
  {
    id: "health",
    name: "Health & Wellness",
    icon: HeartPulse,
    color: colors.features.menstrual,
    features: [
      { id: "menstrual", name: "Menstrual Cycle", icon: Heart, color: colors.features.menstrual },
      { id: "medication", name: "Medication", icon: Pill, color: colors.features.medication },
    ] as FeatureItem[],
  },
  {
    id: "nutrition",
    name: "Food & Hydration",
    icon: Droplets,
    color: colors.features.water,
    features: [
      { id: "water", name: "Water Intake", icon: Droplets, color: colors.features.water },
      { id: "food", name: "Food Tracker", icon: Utensils, color: colors.features.food || "#f59e0b" },
    ] as FeatureItem[],
  },
  {
    id: "sport",
    name: "Sport",
    icon: Dumbbell,
    color: colors.features.sport,
    features: [
      { id: "sport", name: "Sport", icon: Dumbbell, color: colors.features.sport },
    ] as FeatureItem[],
  },
  {
    id: "rest",
    name: "Rest & Reflect",
    icon: Moon,
    color: colors.features.sleep,
    features: [
      { id: "sleep", name: "Sleep Schedule", icon: Moon, color: colors.features.sleep },
      { id: "journal", name: "Journal", icon: BookOpen, color: colors.features.journal },
    ] as FeatureItem[],
  },
];

export function FeaturesSidebar({
  isOpen,
  onClose,
  isClosing = false,
  onStatsClick,
  onSettingsClick,
  onFeatureClick,
}: FeaturesSidebarProps) {
  const [isDarkMode, setIsDarkMode] = useState(
    () => typeof document !== "undefined" && document.documentElement.classList.contains("dark"),
  );
  const [expandedCategories, setExpandedCategories] = useState<Set<string>>(
    () => new Set(categories.map((c) => c.id)),
  );

  const handleFeatureClick = (featureId: string) => {
    window.dispatchEvent(new CustomEvent("openFeature", { detail: { featureId } }));
    onFeatureClick?.(featureId);
    onClose();
  };

  const toggleCategory = (categoryId: string) => {
    setExpandedCategories((prev) => {
      const next = new Set(prev);
      if (next.has(categoryId)) next.delete(categoryId);
      else next.add(categoryId);
      return next;
    });
  };

  const handleToggleDarkMode = () => {
    const next = !isDarkMode;
    setIsDarkMode(next);
    document.documentElement.classList.toggle("dark", next);
  };

  if (!isOpen && !isClosing) return null;

  return (
    <div
      className="fixed inset-0 z-50 bg-black/50 transition-opacity duration-300"
      style={{ opacity: isClosing ? 0 : 1 }}
      onClick={onClose}
    >
      <aside
        className="fixed left-0 top-0 flex h-full w-[min(320px,88vw)] flex-col border-r border-border bg-background shadow-xl"
        style={{
          transform: isClosing ? "translateX(-100%)" : "translateX(0)",
          transition: "transform 300ms cubic-bezier(0.4, 0, 0.2, 1)",
        }}
        onClick={(e) => e.stopPropagation()}
      >
        <div className="flex shrink-0 items-center justify-between border-b border-border px-5 py-4">
          <div>
            <p className="text-xs font-medium uppercase tracking-wide text-muted-foreground">
              Menu
            </p>
            <h2 className="text-lg font-semibold text-foreground">Features</h2>
          </div>
          <Button variant="ghost" size="icon" onClick={onClose} aria-label="Close menu">
            <X className="h-5 w-5" />
          </Button>
        </div>

        <div className="min-h-0 flex-1 overflow-y-auto overscroll-contain px-3 py-3">
          <div className="space-y-1">
            {categories.map((category) => {
              const CategoryIcon = category.icon;
              const isExpanded = expandedCategories.has(category.id);
              return (
                <div key={category.id}>
                  <button
                    type="button"
                    onClick={() => toggleCategory(category.id)}
                    className="flex w-full items-center gap-3 rounded-xl px-3 py-2.5 text-left transition-colors hover:bg-muted/60"
                  >
                    <div
                      className="flex h-9 w-9 shrink-0 items-center justify-center rounded-lg"
                      style={{ backgroundColor: `${category.color}18` }}
                    >
                      <CategoryIcon className="h-4 w-4" style={{ color: category.color }} />
                    </div>
                    <span className="flex-1 text-sm font-medium">{category.name}</span>
                    {isExpanded ? (
                      <ChevronDown className="h-4 w-4 shrink-0 text-muted-foreground" />
                    ) : (
                      <ChevronRight className="h-4 w-4 shrink-0 text-muted-foreground" />
                    )}
                  </button>
                  {isExpanded && (
                    <div className="mb-1 ml-3 space-y-0.5 border-l border-border/80 pl-3">
                      {category.features.map((feature) => {
                        const Icon = feature.icon;
                        return (
                          <button
                            key={feature.id}
                            type="button"
                            onClick={() => handleFeatureClick(feature.id)}
                            className="flex w-full items-center gap-2.5 rounded-lg px-2.5 py-2 text-left text-sm transition-colors hover:bg-muted/50"
                          >
                            <div
                              className="flex h-7 w-7 shrink-0 items-center justify-center rounded-full"
                              style={{ backgroundColor: `${feature.color}20` }}
                            >
                              <Icon className="h-3.5 w-3.5" style={{ color: feature.color }} />
                            </div>
                            <span>{feature.name}</span>
                          </button>
                        );
                      })}
                    </div>
                  )}
                </div>
              );
            })}
          </div>
        </div>

        <div className="shrink-0 space-y-3 border-t border-border px-5 py-4">
          <div className="flex items-center justify-center gap-1">
            <Button
              variant="ghost"
              size="icon"
              className="h-9 w-9"
              onClick={() => {
                onStatsClick?.();
                onClose();
              }}
              title="Statistics"
            >
              <BarChart3 className="h-5 w-5 text-amber-600" />
            </Button>
            <Button
              variant="ghost"
              size="icon"
              className="h-9 w-9"
              onClick={() => {
                onSettingsClick?.();
                onClose();
              }}
              title="Settings"
            >
              <Settings className="h-5 w-5" />
            </Button>
            <Button
              variant="ghost"
              size="icon"
              className="h-9 w-9"
              onClick={handleToggleDarkMode}
              title={isDarkMode ? "Light mode" : "Dark mode"}
            >
              {isDarkMode ? (
                <Sun className="h-5 w-5 text-amber-500" />
              ) : (
                <Moon className="h-5 w-5" />
              )}
            </Button>
          </div>
          <p className="text-center text-[11px] text-muted-foreground">Displini v1.0.0</p>
        </div>
      </aside>
    </div>
  );
}
