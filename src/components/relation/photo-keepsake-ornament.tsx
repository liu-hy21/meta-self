/** Small edge illustrations inspired by Blysch's SummerLoveFrame. */
export function PhotoKeepsakeOrnament({ variant = "floral", className = "" }: { variant?: "floral" | "moon" | "ice" | "crown"; className?: string }) {
  return <svg className={`relation-photo-ornament ${className}`} data-ornament={variant} viewBox="0 0 100 100" fill="none" aria-hidden="true" focusable="false">
    {variant === "floral" ? <>
      <path d="M5 19C30 27 47 9 68 22S75 61 85 94M15 29C40 36 61 16 70 39S71 72 80 85" stroke="#b39b7f" strokeWidth="1.2" />
      <g fill="#d5dfcd" stroke="#9ba88f" strokeWidth=".8">
        <path d="M30 23C15 24 9 13 11 7 24 8 32 14 30 23Z" />
        <path d="M43 21C28 20 23 32 27 38 38 36 44 30 43 21Z" />
        <path d="M77 52C80 35 92 33 97 38 95 52 85 57 77 52Z" />
        <path d="M78 69C62 61 57 69 59 78 69 82 77 78 78 69Z" />
      </g>
      <path d="m14 10 15 12m0 12 13-12m36 29 15-11M62 75l15-5" stroke="#fff9ea" strokeWidth="1.2" />
      {[[61, 23, 13], [79, 59, 9], [40, 22, 7]].map(([x, y, r]) => <g key={x} transform={`translate(${x} ${y})`}>
        {[0, 72, 144, 216, 288].map((angle) => <ellipse key={angle} cy={-r * .45} rx={r * .48} ry={r * .59} transform={`rotate(${angle})`} fill="#fff1e9" stroke="#c89da2" strokeWidth=".8" />)}
        <circle r={r * .25} fill="#d1ac66" /><circle cx="-1" cy="-1" r="1.3" fill="#fff9db" />
      </g>)}
      <path d="m72 34 5 8-5 9-5-9Z" fill="#fffaf0" stroke="#c8af87" />
      <path d="M72 36v12m-4-6h8" stroke="#e3ccaa" />
    </> : variant === "ice" ? <>
      <path d="M3 22h20l12-9h27l17 15-5 24 9 19v24M7 28h20l12-9h20l13 12-5 22 9 20v18" stroke="#809cae" strokeWidth="2" />
      <path d="M3 21h20l12-9h27l17 15-5 24 9 19v24" stroke="#edfaff" strokeWidth="1.2" />
      <g fill="#d5eaf5" stroke="#7fa1b9" strokeWidth=".9" strokeLinejoin="round">
        <path d="m48 20 4-19 10 17-6 17ZM61 29 79 3l1 24-14 15ZM73 42l24-14-8 23-16 7ZM31 18 18 4l-3 14 17 9ZM80 72l15-10-3 21-12 8Z" />
      </g>
      <path d="m52 1 4 34M79 3 66 42m31-14L73 58M18 4l14 23m63 35L80 91" stroke="#fff" strokeWidth="1.2" />
      <path d="m64 24 10 13-10 16-10-16Z" fill="#f2fbff" stroke="#8da9bf" />
      <path d="M64 24v29m-10-16h20m-20 0 10-5 10 5" stroke="#b6cfdf" />
      <path className="relation-photo-glint" d="M64 27v20m-10-10h20M39 6v8m-4-4h8" stroke="white" strokeWidth="1.6" />
    </> : variant === "crown" ? <>
      <path d="M4 25Q30 32 52 19T82 39Q75 61 86 94M10 31Q34 37 56 25T76 43Q70 66 80 89" stroke="#b5a17d" strokeWidth="1.1" />
      <g fill="#e1e9d6" stroke="#a4b195" strokeWidth=".8"><path d="M31 26Q10 27 8 9 26 9 31 26ZM75 60Q88 39 98 45 99 62 75 60ZM49 23Q33 40 22 33 27 19 49 23Z" /></g>
      <path d="m13 13 18 13m-4 5 22-8m28 36 17-11" stroke="#fffdf2" />
      {[[51, 21, 12], [78, 57, 10], [29, 27, 6]].map(([x, y, r]) => <g key={x} transform={`translate(${x} ${y})`}>
        {[0, 60, 120, 180, 240, 300].map((a) => <ellipse key={a} cy={-r * .43} rx={r * .42} ry={r * .6} transform={`rotate(${a})`} fill="#fffdf3" stroke="#c8b794" strokeWidth=".7" />)}
        <circle r={r * .24} fill="#d9b87a" />
      </g>)}
      <path d="m58 30 8-9 8 9-8 16Z" fill="#f5fcff" stroke="#b4b9bd" />
      <path d="m58 30 8 3 8-3m-8-9v25m-8-16h16" stroke="#c9d8df" />
      <path d="m81 72 6-7 6 7-6 12Z" fill="#fffef8" stroke="#c8b794" />
      <g fill="#fffef9" stroke="#cbbb9c" strokeWidth=".6"><circle cx="14" cy="28" r="2" /><circle cx="20" cy="29" r="2" /><circle cx="84" cy="85" r="2" /></g>
      <path className="relation-photo-glint" d="M66 24v16m-8-8h16" stroke="#fff" strokeWidth="1.8" />
    </> : <>
      <path d="M10 22H60Q80 22 80 44V88" stroke="#b5a3be" strokeWidth="1" />
      <path d="M59 6A23 23 0 1 0 85 37A23 23 0 0 1 59 6Z" fill="#fff0c9" stroke="#c5ad89" strokeWidth="1" />
      <path d="M45 20Q40 31 47 39" stroke="#fffdf0" strokeWidth="2" strokeLinecap="round" />
      <path d="m84 52 3 7 7 3-7 3-3 7-3-7-7-3 7-3Z" fill="#eee3ef" stroke="#b6a0bb" strokeWidth=".8" />
      <circle cx="24" cy="17" r="1.5" fill="#c7a86a" /><circle cx="72" cy="83" r="1.5" fill="#c7a86a" />
    </>}
    <g className="relation-photo-glint" stroke="#c8a56b" strokeWidth="1.2" strokeLinecap="round"><path d="M29 7v8m-4-4h8M91 76v8m-4-4h8" /></g>
  </svg>;
}
