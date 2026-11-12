import { afterEach, beforeEach, describe, it, expect, vi } from 'vitest'
import { cleanup, fireEvent, render, screen } from '@testing-library/react'
import { MemoryRouter } from 'react-router-dom'
import App from '../App'

beforeEach(() => vi.spyOn(window, 'scrollTo').mockImplementation(() => {}))
afterEach(() => {
  cleanup()
  vi.restoreAllMocks()
})

function openPage(path) {
  return render(<MemoryRouter initialEntries={[path]}><App /></MemoryRouter>)
}

describe('procurement navigation', () => {
  it('opens the dashboard at the root route', () => {
    openPage('/')
    expect(screen.getByRole('heading', { name: 'Overview' })).toBeTruthy()
  })

  it('keeps an incomplete brief on step one and shows required-field errors', () => {
    openPage('/procurement/new')
    fireEvent.click(screen.getByRole('button', { name: 'Save & Continue' }))
    expect(screen.getByRole('heading', { name: 'Step 1: Brief' })).toBeTruthy()
    expect(screen.getByText('Procurement title is required.')).toBeTruthy()
    expect(screen.getByText('Enter a valid estimated value.')).toBeTruthy()
    expect(screen.queryByRole('heading', { name: /Step 2:/ })).toBeNull()
  })

  it('does not allow skipping straight to Finalize', () => {
    openPage('/procurement/new')
    const finalize = screen.getByRole('button', { name: /Finalize/ })
    expect(finalize.getAttribute('aria-disabled')).toBe('true')
    fireEvent.click(finalize)
    expect(screen.getByRole('heading', { name: 'Step 1: Brief' })).toBeTruthy()
  })
})
