const icons = {
  invite:'<circle cx="9" cy="8" r="4"/><path d="M2 21v-2a7 6 0 0 1 14 0v2m3-14v7m-3.5-3.5h7"/>',
  cup:'<path d="M6 4h12v5a6 6 0 0 1-12 0zM6 5H2q0 8 5 7m11-7h4q0 8-5 7m-5 3v5m-5 1h10"/>',
  sound:'<path d="M3 9h4l5-5v16l-5-5H3zM16 8q4 4 0 8m3-11q7 7 0 14"/>',
  mute:'<path d="M3 9h4l5-5v16l-5-5H3zM16 9l6 6m0-6-6 6"/>',
  cart:'<path d="M1 4h3l3 12h12l3-9H5M10 7l1 5m5-5-1 5"/><circle cx="9" cy="20" r="1"/><circle cx="18" cy="20" r="1"/>',
  list:'<path d="M6 4H4v17h16V4h-2M9 2h6v4H9zM8 11l2 2 5-4m-7 8h8"/>',
  arrow:'<path d="M3 12h17M13 5l7 7-7 7" stroke-width="4"/>',
  dash:'<path d="M14 2L3 14h8l-1 8 11-13h-8z" fill="currentColor"/>',
  time:'<circle cx="12" cy="13" r="8.5"/><path d="M12 8v5l3 1M10 1h4M19 5l1-1"/>',
  copy:'<path d="M8 8h13v13H8zM4 16H2V2h14v2"/>',
}
export const svg=name=>'<svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round">'+icons[name]+'</svg>'
const fruit=[
 '<path fill="#fa4a4c" d="M9 23C12 8 48 6 54 23Q60 37 36 56q-5 4-11-1Q7 39 9 23Z"/><path fill="#4dbe67" d="M28 14Q15 5 12 14l11 5-6 6 14-4 10 5-2-8 11-4q-4-6-14-2l4-7-8-2Z"/><path stroke="#fff1a9" d="M19 29l1 2m11 0v3m12-5-1 2M25 41l1 2m10-2-1 2"/>',
 '<path fill="#c76a33" d="M12 53V33C-1 20 16 6 31 6s38 13 23 29v15q0 6-8 6H18q-6 0-6-3Z"/><path fill="#ffce78" d="M9 50V32C-3 22 10 8 28 8c16 0 29 15 17 24v18q0 5-5 5H14q-5 0-5-5Z"/><path fill="#fff2c9" stroke="none" d="M15 47V29C4 20 19 14 28 14c11 0 23 9 11 16v18H15Z"/><path stroke="#e4b466" d="M23 25h1m8 9h1m-13 7h1"/>',
 '<path fill="#fff" d="M16 19l8-13h19l8 12v35l-9 5-26-4Z"/><path fill="#5dbff2" d="M16 20l26 2v35l-26-3Zm8-14h19v6H24Z"/><path fill="#3187ca" d="m42 22 9-4v35l-9 4Z"/><path fill="white" stroke="none" d="M29 28q-16 20 0 20t0-20"/>',
 '<path fill="#f89581" d="M6 35q0-12 13-17l14-9q16-7 23 9c10 23-25 43-43 35Q6 50 6 35Z"/><path fill="#e54546" stroke="#fff2db" stroke-width="4" d="M10 34q0-10 12-13l14-9q14-5 16 9 2 16-21 23Q9 50 10 34Z"/><ellipse fill="#ffe4b6" cx="37" cy="25" rx="7" ry="6"/>',
 '<path fill="#ff8943" d="m13 6 7 3 6-3 6 3 6-3 6 3 7-3-3 26 3 25-7-3-6 3-6-3-6 3-6-3-7 3 3-25Z"/><path fill="#ffd842" d="M16 17h33l-2 27H16Z"/><ellipse fill="#fff2b8" cx="29" cy="31" rx="9" ry="7" transform="rotate(-27 29 31)"/><path fill="#ffb12e" d="M25 35q12-12 16 1-8 12-16-1Z"/>',
 '<path fill="#d4e5f1" d="M8 20c0-15 39-15 39 0v25c0 14-39 14-39 0Z"/><path fill="#f9fcff" d="M29 30Q49 28 47 20l8 22q-4 12-23 13Z"/><ellipse fill="#fff" cx="28" cy="19" rx="20" ry="10"/><ellipse fill="#ca9463" cx="28" cy="19" rx="8" ry="4"/><path d="M32 43l3-1m6-1 3-1m5-2 1-1" stroke="#75b3d3"/>'
]
export const grocery=i=>'<svg aria-hidden="true" viewBox="0 0 64 64" stroke="#173f43" stroke-width="3.1" stroke-linejoin="round" stroke-linecap="round">'+fruit[i]+'</svg>'
export const mascot='<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 80 80" fill="none" stroke-linejoin="round" stroke-linecap="round"><path d="M39 19Q47 1 68 9Q58 26 39 19Z" stroke="#103d42" stroke-width="5" fill="#8fe46c"/><ellipse cx="39" cy="44" rx="33" ry="28" stroke="#103d42" stroke-width="5" fill="#ff9a29"/><path d="M10 45q15-37 57-10c-3-14-49-29-57 10Z" fill="#ffd34d"/><path d="M24 41v4m30-4v4m-21 3q6 8 12 0" stroke="#173c42" stroke-width="5"/><path stroke="#ff5a39" stroke-width="5" d="M17 49h4m36 0h4"/><path d="M17 35q2-5 7-7" stroke="#fff4c0" stroke-width="5"/></svg>'
