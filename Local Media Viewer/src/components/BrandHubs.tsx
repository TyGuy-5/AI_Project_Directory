import React, { useRef, useState } from 'react';
import { Film, Tv, BookOpen, Image as ImageIcon, Music } from 'lucide-react';
import { BRAND_HUBS } from '../data/mockCuratedLibrary';
import { HubDefinition } from '../types/media';
import { haptics } from '../utils/audioHaptics';

interface BrandHubsProps {
  onSelectHub: (hub: HubDefinition) => void;
}

export const BrandHubs: React.FC<BrandHubsProps> = ({ onSelectHub }) => {
  return (
    <section className="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-6 -mt-8 relative z-30">
      <div className="grid grid-cols-2 sm:grid-cols-3 md:grid-cols-5 gap-3 sm:gap-4.5">
        {BRAND_HUBS.map((hub) => (
          <HubCard key={hub.id} hub={hub} onSelect={onSelectHub} />
        ))}
      </div>
    </section>
  );
};

const HubCard: React.FC<{ hub: HubDefinition; onSelect: (hub: HubDefinition) => void }> = ({
  hub,
  onSelect,
}) => {
  const [isHovered, setIsHovered] = useState(false);
  const videoRef = useRef<HTMLVideoElement | null>(null);
  const cardRef = useRef<HTMLDivElement | null>(null);

  const handleMouseEnter = () => {
    setIsHovered(true);
    haptics.playCardHover();
  };

  const handleMouseLeave = () => {
    setIsHovered(false);
  };

  const getHubIcon = (id: string) => {
    switch (id) {
      case 'cinema': return Film;
      case 'television': return Tv;
      case 'library': return BookOpen;
      case 'exhibition': return ImageIcon;
      case 'acoustics': return Music;
      default: return Film;
    }
  };

  const Icon = getHubIcon(hub.id);

  return (
    <div
      ref={cardRef}
      onMouseEnter={handleMouseEnter}
      onMouseLeave={handleMouseLeave}
      onClick={() => {
        haptics.playCinemaLaunch();
        onSelect(hub);
      }}
      className="hub-card group aspect-[16/9] cursor-pointer flex items-center justify-center relative select-none rounded-xl"
    >
      {/* Background Video playing seamlessly on hover (only mounted when hovered to preserve CPU/GPU) */}
      {isHovered && (
        <video
          ref={videoRef}
          src={hub.videoPreviewUrl}
          autoPlay
          loop
          muted
          playsInline
          preload="none"
          className="absolute inset-0 w-full h-full object-cover transition-opacity duration-300 opacity-70 scale-105 rounded-xl pointer-events-none"
        />
      )}

      {/* Glossy specular light sheen */}
      <div className="glare" />

      {/* Tint Overlay */}
      <div
        className="absolute inset-0 transition-opacity duration-300 rounded-xl"
        style={{
          background: isHovered
            ? `radial-gradient(circle at center, rgba(14,16,23,0.3) 0%, rgba(10,12,16,0.85) 100%)`
            : `linear-gradient(135deg, rgba(28,32,44,0.6) 0%, rgba(12,14,19,0.9) 100%)`
        }}
      />

      {/* Brand Identity Label & Icon */}
      <div className="relative z-10 flex flex-col items-center justify-center space-y-1.5 p-3 text-center transition-transform duration-300 group-hover:scale-105">
        <Icon className="w-5 h-5 sm:w-6 sm:h-6 text-white/80 group-hover:text-champagne-400 transition-colors drop-shadow" />
        <span className="font-bold text-xs sm:text-sm tracking-[0.2em] uppercase text-white font-sans drop-shadow-md">
          {hub.brandLogoText}
        </span>
        <span className="text-[9px] text-zinc-400 font-mono tracking-wider opacity-0 group-hover:opacity-100 transition-opacity duration-200 hidden sm:block">
          {hub.subtitle.split('&')[0]}
        </span>
      </div>

      {/* Accent border highlight */}
      <div
        className="absolute inset-0 rounded-xl border border-transparent group-hover:border-white/40 transition-colors duration-300 pointer-events-none"
      />
    </div>
  );
};
