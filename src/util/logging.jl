"""
Logging utilities for the agent.
"""

using Dates

"""
Log levels for the agent.
"""
@enum LogLevel begin
    DEBUG
    INFO
    WARN
    ERROR
end

"""Global log level."""
const GLOBAL_LOG_LEVEL = Ref(INFO)

"""Set the global log level."""
function set_log_level!(level::LogLevel)
    GLOBAL_LOG_LEVEL[] = level
end

"""
    AgentLogger

Logger for agent operations.
"""
mutable struct AgentLogger
    session_id::UUID
    entries::Vector{Tuple{DateTime, LogLevel, String, String}}
    enabled::Bool
end

AgentLogger(session_id::UUID) = AgentLogger(session_id, [], true)

"""Log a message."""
function log!(logger::AgentLogger, level::LogLevel, component::String, message::String)
    if !logger.enabled || level < GLOBAL_LOG_LEVEL[]
        return
    end

    entry = (now(), level, component, message)
    push!(logger.entries, entry)

    # Also print to console for DEBUG/INFO
    if level >= INFO
        timestamp = Dates.format(now(), "HH:MM:SS.sss")
        level_str = rpad(string(level), 5)
        println("[$timestamp] [$level_str] [$component] $message")
    end
end

"""Log a debug message."""
function debug!(logger::AgentLogger, component::String, message::String)
    log!(logger, DEBUG, component, message)
end

"""Log an info message."""
function info!(logger::AgentLogger, component::String, message::String)
    log!(logger, INFO, component, message)
end

"""Log a warning message."""
function warn!(logger::AgentLogger, component::String, message::String)
    log!(logger, WARN, component, message)
end

"""Log an error message."""
function error!(logger::AgentLogger, component::String, message::String)
    log!(logger, ERROR, component, message)
end

"""Get all log entries."""
function get_log(logger::AgentLogger)::Vector{Tuple{DateTime, LogLevel, String, String}}
    logger.entries
end

"""Get log entries for a specific component."""
function get_log(logger::AgentLogger, component::String)
    filter(e -> e[3] == component, logger.entries)
end

"""Get log entries at or above a specific level."""
function get_log(logger::AgentLogger, min_level::LogLevel)
    filter(e -> e[2] >= min_level, logger.entries)
end

"""Format log entries as a string."""
function format_log(logger::AgentLogger)::String
    lines = String[]
    for (ts, level, component, message) in logger.entries
        timestamp = Dates.format(ts, "yyyy-mm-dd HH:MM:SS.sss")
        push!(lines, "[$timestamp] [$(rpad(string(level), 5))] [$component] $message")
    end
    join(lines, "\n")
end

"""Clear the log."""
function clear_log!(logger::AgentLogger)
    empty!(logger.entries)
end

"""Enable logging."""
function enable!(logger::AgentLogger)
    logger.enabled = true
end

"""Disable logging."""
function disable!(logger::AgentLogger)
    logger.enabled = false
end

# Export
export LogLevel, DEBUG, INFO, WARN, ERROR
export AgentLogger, log!, debug!, info!, warn!, error!
export get_log, format_log, clear_log!, enable!, disable!
export set_log_level!
