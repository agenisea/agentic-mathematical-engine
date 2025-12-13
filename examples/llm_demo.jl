#!/usr/bin/env julia
"""
LLM-Powered Agentic Mathematical Engine Demo

This script demonstrates the multi-agent LLM pipeline with real-time event feedback.

Prerequisites:
1. Install Ollama: https://ollama.ai
2. Pull the DeepSeek-R1 model: `ollama pull deepseek-r1:latest`
3. Ensure Ollama is running: `ollama serve`

Usage:
    julia examples/llm_demo.jl
"""

using Pkg
Pkg.activate(".")

using AgenticMathematicalEngine

# ANSI color codes for terminal output
const RESET = "\033[0m"
const BOLD = "\033[1m"
const DIM = "\033[2m"
const GREEN = "\033[32m"
const YELLOW = "\033[33m"
const BLUE = "\033[34m"
const MAGENTA = "\033[35m"
const CYAN = "\033[36m"
const RED = "\033[31m"

"""Format event for terminal display."""
function format_event(event::PipelineEvent)
    type_str = string(event.type)
    agent_str = event.agent !== nothing ? string(event.agent) : ""

    # Color based on event type
    color = if occursin("COMPLETE", type_str) || occursin("PASS", type_str)
        GREEN
    elseif occursin("FAIL", type_str) || occursin("ERROR", type_str)
        RED
    elseif occursin("WARN", type_str)
        YELLOW
    elseif occursin("THINKING", type_str) || occursin("TOKEN", type_str)
        DIM
    elseif occursin("START", type_str)
        CYAN
    elseif occursin("PLAN", type_str)
        MAGENTA
    else
        RESET
    end

    # Format progress bar if available
    progress_str = if event.progress !== nothing
        pct = round(Int, event.progress * 100)
        bar_len = 20
        filled = round(Int, event.progress * bar_len)
        bar = "█" ^ filled * "░" ^ (bar_len - filled)
        " [$bar] $pct%"
    else
        ""
    end

    # Format message
    msg = event.message
    if length(msg) > 80
        msg = msg[1:77] * "..."
    end

    return "$color[$type_str]$RESET $(BOLD)$agent_str$(RESET)$progress_str $msg"
end

"""Run a demo query with real-time feedback."""
function run_demo(query::String)
    println("\n$(BOLD)$(BLUE)═══════════════════════════════════════════════════════════════$(RESET)")
    println("$(BOLD)Query:$(RESET) $query")
    println("$(BOLD)$(BLUE)═══════════════════════════════════════════════════════════════$(RESET)\n")

    # Check LLM status first
    status = check_llm_status()
    if !status[:available]
        println("$(RED)$(BOLD)ERROR:$(RESET) Ollama not available!")
        println("$(DIM)$(status[:error])$(RESET)")
        println("\nFalling back to rule-based mode...\n")

        # Use rule-based fallback
        response = solve(query)
        println("\n$(BOLD)Result:$(RESET)")
        println(response.result)
        return response
    end

    if !status[:model_ready]
        println("$(YELLOW)$(BOLD)WARNING:$(RESET) Model '$(status[:model])' not found")
        println("$(DIM)Available models: $(join(status[:all_models], ", "))$(RESET)")
        println("\nPull the model with: ollama pull $(status[:model])\n")
    end

    # Create supervisor config to get event bus
    config = AgenticMathematicalEngine.Supervisor.SupervisorConfig()
    events = subscribe(config.event_bus)

    # Start event display in background
    display_task = @async begin
        token_buffer = IOBuffer()
        in_thinking = false

        for event in events
            # Handle LLM tokens specially (stream them)
            if event.type == LLM_TOKEN
                token = get(event.data, :token, "")
                if !in_thinking
                    print("$(DIM)")
                    in_thinking = true
                end
                print(token)
                continue
            end

            # End token streaming
            if in_thinking
                println("$(RESET)")
                in_thinking = false
            end

            # Display formatted event
            println(format_event(event))

            # Break on completion
            if event.type == PIPELINE_COMPLETE || event.type == PIPELINE_FAILED
                break
            end
        end
    end

    # Run the pipeline
    println("$(DIM)Starting LLM pipeline...$(RESET)\n")
    response, _ = AgenticMathematicalEngine.Supervisor.run_pipeline(query, config=config)

    # Wait for display to finish
    wait(display_task)

    # Show final result
    println("\n$(BOLD)$(GREEN)═══════════════════════════════════════════════════════════════$(RESET)")
    println("$(BOLD)Final Result:$(RESET)")
    println("$(BOLD)$(GREEN)═══════════════════════════════════════════════════════════════$(RESET)\n")

    if response.result isa Dict
        for (k, v) in response.result
            println("  $(BOLD)$k:$(RESET) $v")
        end
    else
        println(response.result)
    end

    println("\n$(BOLD)Confidence:$(RESET) $(round(response.confidence * 100, digits=1))%")

    if !isempty(response.explanation.summary)
        println("\n$(BOLD)Explanation:$(RESET)")
        println(response.explanation.summary)
    end

    return response
end

"""Interactive mode - continuously accept queries."""
function interactive_mode()
    println("""
    $(BOLD)$(CYAN)
    ╔═══════════════════════════════════════════════════════════════╗
    ║  Amy - Agentic Mathematical Reasoning Engine                  ║
    ║  Powered by DeepSeek-R1 via Ollama                            ║
    ╚═══════════════════════════════════════════════════════════════╝
    $(RESET)

    $(DIM)Enter a mathematical query, or type 'quit' to exit.$(RESET)
    $(DIM)Example queries:$(RESET)
      - Design a Hohmann transfer from Earth to Mars
      - What is the derivative of x³ + 2x²?
      - Analyze the stability of dx/dt = x - x³
      - Compute orbital velocity at 400km altitude

    """)

    while true
        print("$(BOLD)$(CYAN)query>$(RESET) ")
        query = readline()

        if isempty(strip(query))
            continue
        end

        if lowercase(strip(query)) in ["quit", "exit", "q"]
            println("\n$(DIM)Goodbye!$(RESET)")
            break
        end

        try
            run_demo(query)
        catch e
            println("$(RED)$(BOLD)Error:$(RESET) $e")
            if e isa Exception
                showerror(stdout, e, catch_backtrace())
            end
        end
    end
end

# Main
if abspath(PROGRAM_FILE) == @__FILE__
    if length(ARGS) > 0
        # Run single query from command line
        query = join(ARGS, " ")
        run_demo(query)
    else
        # Interactive mode
        interactive_mode()
    end
end
