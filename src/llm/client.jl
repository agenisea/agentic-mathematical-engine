"""
Ollama HTTP client for local LLM inference.
Supports both streaming (for token events) and non-streaming modes.
"""

module OllamaClient

using HTTP
using JSON3
using UUIDs
using Dates

# Import types from parent module
using ..AgenticMathematicalEngine: LLMConfig, LLMRequest, LLMResponse, ChatMessage,
    MessageRole, SYSTEM_ROLE, USER_ROLE, ASSISTANT_ROLE,
    AgentRole, EventType, LLM_TOKEN, LLM_REQUEST, LLM_RESPONSE,
    EventChannel, emit!, emit_llm_token!

export chat, chat_with_events, generate, list_models, is_available
export OllamaError

"""Custom error type for Ollama errors."""
struct OllamaError <: Exception
    message::String
    status_code::Union{Int, Nothing}
end

Base.showerror(io::IO, e::OllamaError) = print(io, "OllamaError: ", e.message,
    e.status_code !== nothing ? " (HTTP $(e.status_code))" : "")

#=============================================================================
  Helper Functions
=============================================================================#

"""Convert MessageRole enum to string for JSON."""
function role_to_string(role::MessageRole)::String
    role == SYSTEM_ROLE ? "system" :
    role == USER_ROLE ? "user" : "assistant"
end

"""Build JSON payload for chat request."""
function build_chat_payload(request::LLMRequest)::String
    messages = [
        Dict("role" => role_to_string(m.role), "content" => m.content)
        for m in request.messages
    ]

    payload = Dict(
        "model" => request.model,
        "messages" => messages,
        "stream" => request.stream,
        "options" => Dict(
            "temperature" => request.temperature,
            "num_predict" => request.max_tokens
        )
    )

    return JSON3.write(payload)
end

"""Parse chat response from JSON."""
function parse_chat_response(json_str::String)::LLMResponse
    try
        data = JSON3.read(json_str)

        content = get(get(data, :message, Dict()), :content, "")
        model = get(data, :model, "")
        done = get(data, :done, true)
        total_duration = get(data, :total_duration, 0)
        prompt_eval_count = get(data, :prompt_eval_count, 0)
        eval_count = get(data, :eval_count, 0)

        return LLMResponse(
            content,
            model,
            done,
            total_duration,
            prompt_eval_count,
            eval_count,
            true,
            nothing
        )
    catch e
        return LLMResponse("Failed to parse response: $(e)")
    end
end

#=============================================================================
  Main API Functions
=============================================================================#

"""
Check if Ollama is available at the configured URL.
"""
function is_available(config::LLMConfig)::Bool
    try
        response = HTTP.get(
            "$(config.base_url)/api/tags",
            readtimeout=5,
            connect_timeout=5
        )
        return response.status == 200
    catch
        return false
    end
end

"""
List available models.
"""
function list_models(config::LLMConfig)::Vector{String}
    try
        response = HTTP.get(
            "$(config.base_url)/api/tags",
            readtimeout=config.timeout_ms ÷ 1000
        )

        data = JSON3.read(String(response.body))
        models = get(data, :models, [])
        return [get(m, :name, "") for m in models]
    catch e
        throw(OllamaError("Failed to list models: $(e)", nothing))
    end
end

"""
Send a chat request to Ollama (non-streaming).
Returns complete response when done.
"""
function chat(config::LLMConfig, messages::Vector{ChatMessage})::LLMResponse
    request = LLMRequest(config, messages, stream=false)

    try
        payload = build_chat_payload(request)

        response = HTTP.post(
            "$(config.base_url)/api/chat",
            ["Content-Type" => "application/json"],
            payload,
            readtimeout=config.timeout_ms ÷ 1000,
            connect_timeout=10
        )

        if response.status != 200
            return LLMResponse("HTTP error: $(response.status)")
        end

        return parse_chat_response(String(response.body))

    catch e
        if e isa HTTP.TimeoutError
            return LLMResponse("Request timed out after $(config.timeout_ms)ms")
        elseif e isa HTTP.ConnectError
            return LLMResponse("Failed to connect to Ollama at $(config.base_url)")
        else
            return LLMResponse("Request failed: $(e)")
        end
    end
end

"""
Send a chat request with streaming token events.
Streams tokens to event bus, but returns complete response at end.
"""
function chat_with_events(
    config::LLMConfig,
    messages::Vector{ChatMessage},
    event_bus::EventChannel,
    agent::AgentRole
)::LLMResponse

    request = LLMRequest(config, messages, stream=true)
    response_buffer = IOBuffer()
    token_count = 0
    total_duration = 0
    prompt_tokens = 0

    try
        payload = build_chat_payload(request)

        HTTP.open("POST", "$(config.base_url)/api/chat",
            ["Content-Type" => "application/json"],
            readtimeout=config.timeout_ms ÷ 1000,
            connect_timeout=10
        ) do io
            write(io, payload)
            HTTP.closewrite(io)

            # Buffer for accumulating partial lines
            line_buffer = IOBuffer()

            # Read streaming response using chunked reads (avoids byte-by-byte warning)
            while !eof(io)
                # Read available data in chunks
                chunk_data = readavailable(io)
                isempty(chunk_data) && (sleep(0.001); continue)

                # Process each byte looking for newlines
                for byte in chunk_data
                    if byte == UInt8('\n')
                        line = String(take!(line_buffer))
                        isempty(line) && continue

                        try
                            chunk = JSON3.read(line)

                            # Extract token from message content
                            if haskey(chunk, :message) && haskey(chunk.message, :content)
                                token = chunk.message.content
                                if !isempty(token)
                                    write(response_buffer, token)
                                    token_count += 1

                                    # Emit token event for real-time visibility
                                    emit_llm_token!(event_bus, agent, token, token_count)
                                end
                            end

                            # Check if done
                            if get(chunk, :done, false)
                                total_duration = get(chunk, :total_duration, 0)
                                prompt_tokens = get(chunk, :prompt_eval_count, 0)
                                @goto done_reading
                            end
                        catch parse_err
                            # Skip malformed chunks
                            continue
                        end
                    else
                        write(line_buffer, byte)
                    end
                end
            end
            @label done_reading
        end

        # Return complete response
        full_content = String(take!(response_buffer))
        return LLMResponse(
            full_content,
            config.model,
            true,
            total_duration,
            prompt_tokens,
            token_count,
            true,
            nothing
        )

    catch e
        if e isa HTTP.TimeoutError
            return LLMResponse("Request timed out after $(config.timeout_ms)ms")
        elseif e isa HTTP.ConnectError
            return LLMResponse("Failed to connect to Ollama at $(config.base_url)")
        else
            return LLMResponse("Request failed: $(e)")
        end
    end
end

"""
Simple text generation (non-chat mode).
"""
function generate(config::LLMConfig, prompt::String)::LLMResponse
    try
        payload = JSON3.write(Dict(
            "model" => config.model,
            "prompt" => prompt,
            "stream" => false,
            "options" => Dict(
                "temperature" => config.temperature,
                "num_predict" => config.max_tokens
            )
        ))

        response = HTTP.post(
            "$(config.base_url)/api/generate",
            ["Content-Type" => "application/json"],
            payload,
            readtimeout=config.timeout_ms ÷ 1000,
            connect_timeout=10
        )

        if response.status != 200
            return LLMResponse("HTTP error: $(response.status)")
        end

        data = JSON3.read(String(response.body))
        content = get(data, :response, "")
        total_duration = get(data, :total_duration, 0)
        prompt_tokens = get(data, :prompt_eval_count, 0)
        eval_count = get(data, :eval_count, 0)

        return LLMResponse(
            content,
            config.model,
            true,
            total_duration,
            prompt_tokens,
            eval_count,
            true,
            nothing
        )

    catch e
        if e isa HTTP.TimeoutError
            return LLMResponse("Request timed out after $(config.timeout_ms)ms")
        elseif e isa HTTP.ConnectError
            return LLMResponse("Failed to connect to Ollama at $(config.base_url)")
        else
            return LLMResponse("Request failed: $(e)")
        end
    end
end

#=============================================================================
  Utility Functions
=============================================================================#

"""
Build messages array from system prompt and user content.
"""
function build_messages(system_prompt::String, user_content::String)::Vector{ChatMessage}
    messages = ChatMessage[]
    if !isempty(system_prompt)
        push!(messages, ChatMessage(SYSTEM_ROLE, system_prompt))
    end
    push!(messages, ChatMessage(USER_ROLE, user_content))
    return messages
end

"""
Build messages with conversation history.
"""
function build_messages_with_history(
    system_prompt::String,
    history::Vector{Tuple{String, String}},  # (user, assistant) pairs
    user_content::String
)::Vector{ChatMessage}
    messages = ChatMessage[]

    if !isempty(system_prompt)
        push!(messages, ChatMessage(SYSTEM_ROLE, system_prompt))
    end

    for (user_msg, assistant_msg) in history
        push!(messages, ChatMessage(USER_ROLE, user_msg))
        push!(messages, ChatMessage(ASSISTANT_ROLE, assistant_msg))
    end

    push!(messages, ChatMessage(USER_ROLE, user_content))
    return messages
end

end # module OllamaClient
