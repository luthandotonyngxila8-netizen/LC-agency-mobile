import { useMemo, useState } from 'react'
import { format } from 'date-fns'
import type { Task } from '../types'
import { getHealth, sortByUrgency } from '../lib/progress'
import { topLevel } from '../lib/tree'
import { TaskCard } from './TaskCard'
import { WeekProgress } from './WeekProgress'

interface Props {
  /** Every task, flat. The dashboard shows projects; sub-projects live inside them. */
  tasks: Task[]
  onOpen: (task: Task) => void
  onNew: () => void
}

type Filter = 'active' | 'all' | 'done'

const FILTERS: { id: Filter; label: string }[] = [
  { id: 'active', label: 'Active' },
  { id: 'all', label: 'All' },
  { id: 'done', label: 'Done' },
]

export function Dashboard({ tasks, onOpen, onNew }: Props) {
  const [filter, setFilter] = useState<Filter>('active')

  // Projects only. A sub-project appearing beside its own parent would double
  // count it in the summary and bury the project it belongs to.
  const ordered = useMemo(() => sortByUrgency(topLevel(tasks)), [tasks])

  // The single most pressing task gets the full-width timeline treatment —
  // this is the "where am I right now" view the client opens the app for.
  const focus = ordered.find((task) => task.status !== 'done')

  // Counted over everything, projects and parts alike. Counting only projects
  // hid a part that was weeks overdue behind a project sitting comfortably
  // inside its own dates — the exact "it says green but it's already in
  // trouble" case. Over-counting an alarm is the safe direction.
  const counts = useMemo(() => {
    const byHealth = tasks.map((task) => getHealth(task))
    return {
      overdue: byHealth.filter((health) => health === 'overdue').length,
      dueSoon: byHealth.filter((health) => health === 'due_soon').length,
      running: tasks.filter((task) => task.status === 'in_progress').length,
    }
  }, [tasks])

  const visible = ordered.filter((task) => {
    if (filter === 'all') return true
    if (filter === 'done') return task.status === 'done'
    return task.status !== 'done'
  })

  return (
    <div className="dashboard">
      <header className="dashboard__header">
        <div>
          <p className="dashboard__date">{format(new Date(), 'EEEE d MMMM')}</p>
          <h1>Where you are right now</h1>
        </div>
        <button type="button" className="button" onClick={onNew}>
          + New task
        </button>
      </header>

      <section className="summary" aria-label="Summary">
        <div className="summary__stat">
          <strong>{counts.running}</strong>
          <span>in flight</span>
        </div>
        <div className="summary__stat" data-tone="warn">
          <strong>{counts.dueSoon}</strong>
          <span>due this week</span>
        </div>
        <div className="summary__stat" data-tone="bad">
          <strong>{counts.overdue}</strong>
          <span>past deadline</span>
        </div>
      </section>

      {focus && (
        <section className="focus" aria-label="Current focus">
          <div className="focus__label">Closest deadline</div>
          <button type="button" className="focus__hit" onClick={() => onOpen(focus)}>
            <h2>{focus.title}</h2>
            <WeekProgress task={focus} variant="hero" />
            <p className="focus__end-state">
              <span>Done when:</span> {focus.endState}
            </p>
          </button>
        </section>
      )}

      <section className="task-list" aria-label="Tasks">
        <div className="task-list__header">
          <h2>Your tasks</h2>
          <div className="segmented segmented--sm" role="group" aria-label="Filter tasks">
            {FILTERS.map((option) => (
              <button
                key={option.id}
                type="button"
                className="segmented__option"
                aria-pressed={filter === option.id}
                onClick={() => setFilter(option.id)}
              >
                {option.label}
              </button>
            ))}
          </div>
        </div>

        {visible.length === 0 ? (
          <p className="empty">
            {/* Say why it's empty. "Add a task" under the Done filter, with
                five tasks in flight, is the wrong instruction. */}
            {ordered.length === 0 ? (
              <>
                Nothing here yet.{' '}
                <button type="button" className="link" onClick={onNew}>
                  Add a task
                </button>{' '}
                to start the clock.
              </>
            ) : filter === 'done' ? (
              'Nothing finished yet.'
            ) : (
              'Everything here is done.'
            )}
          </p>
        ) : (
          <div className="task-grid">
            {visible.map((task) => (
              <TaskCard key={task.id} task={task} tasks={tasks} onOpen={onOpen} />
            ))}
          </div>
        )}
      </section>
    </div>
  )
}
