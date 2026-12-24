// Each sequence shows a plain example, the open picker, one real filter
// result per keypress, then Return. The mix uses the same edit points.
export const searches=[
  {name:'blood',start:17,open:20,keys:[20.45,20.68,20.93,21.11,21.32],enter:22},
  {name:'python',start:24,open:24.19,keys:[24.39,24.54,24.72,24.88,25.05,25.19],enter:25.5},
  {name:'php',start:27,open:27.22,keys:[27.44,27.67,27.92],enter:28.5},
  {name:'ruby',start:30,open:30.22,keys:[30.46,30.71,30.93,31.15],enter:31.5}
]
export const extraCode=8, extraRipple=5, extraAgent=8
export const duration=48+extraCode+extraRipple+extraAgent

// Expanded shots hold the old edit clock until the next scene.
// Both clocks must move forward even at the edges of the holds.
export function editorTime(t){
  const edit=Math.min(t,Math.max(25.5,t-extraCode))
  return Math.min(edit,Math.max(29.5,edit-extraAgent))
}
export const diagramSteps=[34,34.35,34.93,35.52], tabClick=37.2
export const agentSteps=[38,41.32,43.53]

// Action captures are keyed to film seconds. The original Three.js
// camera moves and theme changes run on the shorter editor timeline.
export function productScene(time){
  if(time>=diagramSteps[0] && time<agentSteps[0])return 'actions'
  if(time>=agentSteps[0] && time<agentSteps[0]+extraAgent)return 'agents'
  const t=editorTime(time)
  if(t>=37)return 'cascade'
  if(t>=34)return 'builder'
  if(t>=30)return 'themes'
  if(t>=17)return 'languages'
  return 'editor'
}

// [animation second, measured attack in impact69.wav]. Read in either
// direction so a capture and its sound effect always travel together.
// Only the picture is retimed. The recording plays at native speed.
export const cuts=[
  [0,0],[.45,.28],[1.61,1.10],[4.17,3.55],[5.10,4.91],[6,5.47],
  // Slash, filter, grid, insert, fill rows, switch mode and check.
  [7.98,7.64],[8.97,8.73],[9.24,9.02],[9.48,9.28],[10,9.83],
  [10.58,10.12],[10.85,10.37],[11.52,10.92],[12,11.46],[12.16,11.75],
  [12.71,12.30],[13.49,13.10],[13.88,13.64],[15,15.28],[16,16.37],
  // First chorus. Picker and Return on separate hits for each example.
  [17,17.45],[18,18.54],[20,19.65],[20.45,20.16],[20.68,20.44],
  [20.93,20.71],[21.11,21.02],[21.32,21.27],[22,21.80],
  [24,23.45],[24.19,24.01],[24.39,24.29],[24.54,24.54],[24.72,24.81],
  [24.88,25.09],[25.05,25.38],[25.19,25.62],[25.5,26.18],
  [27,27.80],[27.22,28.38],[27.44,28.64],[27.67,28.89],[27.92,29.16],
  [28.5,29.45],[30,30.55],[30.22,31.07],[30.46,31.35],[30.71,31.63],
  [30.93,31.90],[31.15,32.16],[31.5,32.72],
  // Drum break. Each node lands on its own hit, then tabs and agents.
  [34,34.91],[34.35,35.45],[34.93,36],[35.52,36.54],[36.5,37.07],
  [37.2,37.64],[38,38.73],[38.41,39.01],[39.65,39.81],[41.32,41.31],
  [42.43,41.99],[43.53,43.09],[43.75,43.64],
  // Refrain, theme builder, dive, contact, rebound and title.
  [46,45.81],[47,46.91],[48,48.01],[49,49.08],[50,50.17],[51.42,51.81],
  [53,52.90],[54.6,54.56],[56,55.63],[57.4,56.79],[58.27,57.83],
  [59.2,58.92],[62.4,62.59],[62.68,62.73],[63.53,63.45],[duration,duration]
]
function translate(time,column){
  const i=cuts.findIndex(point=>point[column]>time)
  if(i<=0)return time
  const from=cuts[i-1],to=cuts[i]
  const p=(time-from[column])/(to[column]-from[column])
  return from[1-column]+p*(to[1-column]-from[1-column])
}
export const soundtrackTime=animation=>translate(animation,0)
export const animationTime=seconds=>translate(seconds,1)
